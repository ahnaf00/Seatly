#!/usr/bin/env bash
# Availability report (#660617, PLT-MH5-05, NFR-AVL-01). Run it in the DEV VM.
# Counts one scheduled browse probe per minute for each of home and events.
# Uses the service window on weekdays, excluding the two December holidays.
# Lists gaps in collection, failed probes and periods when alerts were firing.
# Compares availability with the SLO both with and without missing samples.
# Usage: bash /seatly/ops/monitoring/sli-report.sh <dev|prod> <YYYY-MM-DD>[..YYYY-MM-DD] [report.txt]
set -euo pipefail
set +x
export LC_ALL=C

# These UTC times match prod-working-hours in alertmanager.yml.
window_open=03:10
window_close=11:55
PROMETHEUS_URL=${PROMETHEUS_URL:-http://127.0.0.1:9090}

usage() {
  printf '%s\n' 'Usage: bash /seatly/ops/monitoring/sli-report.sh <dev|prod> <YYYY-MM-DD>[..YYYY-MM-DD] [report.txt]' >&2
  exit 2
}

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

check_output() {
  if [[ -e $out || -L $out ]]; then
    printf 'File already exists: %s\n' "$out" >&2
    usage
  fi
}

[[ $# == 2 || $# == 3 ]] || usage
environment=$1
[[ $environment == dev || $environment == prod ]] || usage
job=blackbox-$environment
date_pattern='[0-9]{4}-[0-9]{2}-[0-9]{2}'
[[ $2 =~ ^($date_pattern)(\.\.($date_pattern))?$ ]] || usage
first=${BASH_REMATCH[1]}
last=${BASH_REMATCH[3]:-$first}
out=${3-}
if [[ $# == 3 ]]; then
  [[ -n $out ]] || usage
  check_output
fi

for tool in curl date jq awk tee; do
  command -v "$tool" > /dev/null || die "$tool is required."
done

midnight() {
  local parsed
  parsed=$(date -u -d "$1" '+%F %s' 2> /dev/null) || return 1
  [[ ${parsed% *} == "$1" ]] || return 1
  printf '%s\n' "${parsed##* }"
}

first_epoch=$(midnight "$first") || usage
last_epoch=$(midnight "$last") || usage
(( first_epoch <= last_epoch && last_epoch - first_epoch < 15 * 86400 )) || usage
now=$(date -u +%s)
days=()
declare -A starts ends
service_days=0
for ((epoch=first_epoch; epoch<=last_epoch; epoch+=86400)); do
  day=$(date -u -d "@$epoch" +%F)
  days+=("$day")
  weekday=$(date -u -d "@$epoch" +%u)
  if [[ $weekday -gt 5 || $day == *-12-16 || $day == *-12-25 ]]; then
    continue
  fi
  start=$(date -u -d "$day $window_open" +%s)
  end=$(date -u -d "$day $window_close" +%s)
  (( end <= now )) || die "The service window for $day has not ended yet."
  (( start >= now - 15 * 86400 )) || die "The service window for $day starts outside the 15-day Prometheus retention period."
  starts[$day]=$start
  ends[$day]=$end
  service_days=$((service_days + 1))
done

query() {
  local selector=$1 response
  if ! response=$(curl -sS --fail --max-time 30 -G "${PROMETHEUS_URL%/}/api/v1/query" \
    --data-urlencode "query=$selector" --data-urlencode "time=$end"); then
    die "Prometheus request failed for $day ($selector)."
  fi
  if ! jq -cse 'select(length == 1) | .[0]
      | select(.status == "success" and .data.resultType == "matrix")
      | .data.result | select(type == "array")' <<< "$response"; then
    die "Prometheus did not return a successful range result for $day ($selector)."
  fi
}

# Dhaka is UTC+6 all year. Keep fractional seconds for gap comparisons.
jq_clock='def clock: floor | (strftime("%H:%M:%S") + " UTC / "
  + (. + 21600 | strftime("%H:%M")) + " Dhaka");'

probe_records() {
  jq -r --argjson start "$start" --argjson stop "$end" --argjson scheduled "$scheduled" \
    "$jq_clock"'
    def entry_samples($entry):
      [.[] | select(.metric.entry == $entry) | .values[]]
      | group_by(.[0])
      # If duplicate series disagree at a timestamp, the failure takes priority.
      | map(min_by(.[1]));

    def gaps($row):
      ([$start] + [$row.samples[][0]] + [$stop]) as $times
      | range(1; $times | length) as $i
      | $times[$i-1] as $from | $times[$i] as $to
      | ($to - $from) as $step
      | select($step > 90)
      | (if $i == ($times | length) - 1 then ($step / 60 | floor)
         else (($step / 60 | round) - 1) end) as $minutes
      | ["gap", "\($row.entry)  \($from | clock) to \($to | clock)  (about \($minutes) missing minute(s))"];

    [. as $series | ("home", "events") as $entry
      | {entry: $entry, samples: ($series | entry_samples($entry))}] as $rows
    | ( ($rows[] | . as $row | (.samples | length) as $count
          | ([$count, $scheduled] | min) as $collected
          | ["row", .entry, $collected, ($scheduled - $collected),
             ([.samples[] | select(.[1] == "1")] | length),
             ([.samples[] | select(.[1] == "0")] | length)],
            (select($count > $scheduled)
              | ["note", "\(.entry) had \($count) distinct samples. Collected is capped at \($scheduled)."]),
            gaps($row)),
        ([$rows[] | .entry as $entry | .samples[] | select(.[1] == "0")
          | [.[0], $entry]] | sort
          | (.[:30][] | ["failure", "\(.[1])  \(.[0] | clock)"]),
            (select(length > 30) | ["failure", "... \(length - 30) more"])) )
    | @tsv'
}

alert_periods() {
  jq -r --argjson stop "$end" "$jq_clock"'
    group_by([.metric.alertname, .metric.service])[]
    | (.[0].metric.alertname // "(unspecified)") as $name
    | (.[0].metric.service // "(unspecified)") as $service
    | [.[].values[][0]] | unique
    | reduce .[] as $time ([];
        if length == 0 or $time - .[-1][1] > 90 then . + [[$time, $time]]
        else .[-1][1] = $time end)
    | .[] | [$name, $service, (.[0] | clock), "to", ((.[1] | clock)
        + (if $stop - .[1] <= 60 then " (still firing at window end)" else "" end))]
    | map([.] | @tsv) | join("  ")'
}

row_format='%-10s  %-6s  %9s  %9s  %7s  %10s  %6s\n'
table=()
notes=()
gaps=()
failures=()
alerts=()
total_scheduled=0
total_collected=0
total_missing=0
total_successful=0
total_failed=0
for day in "${days[@]}"; do
  if [[ ! ${starts[$day]+present} ]]; then
    table+=("$day  not a service day")
    continue
  fi
  start=${starts[$day]}
  end=${ends[$day]}
  scheduled=$(((end - start) / 60))
  # The range selector returns raw samples in (start, end].
  records=$(query "probe_success{job=\"$job\"}[${scheduled}m]" | probe_records) \
    || die "Could not read the browse probes for $day."
  while IFS=$'\t' read -r kind entry collected missing successful failed; do
    case $kind in
      row)
        table+=("$(printf "$row_format" "$day" "$entry" "$scheduled" "$collected" "$missing" "$successful" "$failed")")
        total_scheduled=$((total_scheduled + scheduled))
        total_collected=$((total_collected + collected))
        total_missing=$((total_missing + missing))
        total_successful=$((total_successful + successful))
        total_failed=$((total_failed + failed))
        ;;
      gap) gaps+=("$day  $entry") ;;
      failure) failures+=("$day  $entry") ;;
      note) notes+=("$day  $entry") ;;
    esac
  done <<< "$records"
  periods=$(query "ALERTS{alertstate=\"firing\",env=\"$environment\"}[${scheduled}m]" | alert_periods) \
    || die "Could not read the firing alerts for $day."
  if [[ -n $periods ]]; then
    while IFS= read -r period; do alerts+=("$day  $period"); done <<< "$periods"
  fi
done

print_sli() {
  local label=$1 denominator=$2 note=${3-} result='not met' percentage
  if (( denominator == 0 )); then
    printf '%-32s  no data%s\n' "$label" "$note"
    return
  fi
  if (( total_successful * 100 >= 99 * denominator )); then result=met; fi
  percentage=$(awk -v n="$total_successful" -v d="$denominator" 'BEGIN {printf "%.2f", 100 * n / d}')
  printf '%-32s  %s %%  SLO %s%s\n' "$label" "$percentage" "$result" "$note"
}

section() {
  printf '\n%s\n' "$1"
  shift
  if (( $# )); then printf '%s\n' "$@"; else printf 'none\n'; fi
}

report() {
  printf 'Seatly availability report\n'
  printf 'Environment   %s (job %s)\n' "$environment" "$job"
  printf 'Period        %s to %s, %d service day(s)\n' "$first" "$last" "$service_days"
  printf 'Window        09:10-17:55 Asia/Dhaka (%s-%s UTC) on each service day\n' "$window_open" "$window_close"
  printf 'SLI           successful one-minute probes / scheduled probes, entries home (/) and events (/api/events)\n'
  printf 'SLO           99.00 %%\n\n'
  printf "$row_format" Day Entry Scheduled Collected Missing Successful Failed
  printf '%s\n' "${table[@]}"
  printf "$row_format" Total '' "$total_scheduled" "$total_collected" "$total_missing" "$total_successful" "$total_failed"
  if (( ${#notes[@]} )); then printf 'Note: %s\n' "${notes[@]}"; fi
  printf '\n%-32s  %d\n' 'Numerator (successful probes)' "$total_successful"
  printf '%-32s  %d\n' 'Denominator (scheduled probes)' "$total_scheduled"
  printf '%-32s  %d\n' 'Missing samples' "$total_missing"
  print_sli 'SLI, missing counted as failures' "$total_scheduled"
  print_sli 'SLI, gaps as incidents' "$((total_scheduled - total_missing))" \
    '  (valid only if every gap listed above is recorded as an instrumentation incident (AS-08))'
  section 'Gaps (missing data)' "${gaps[@]}"
  section 'Failed probes' "${failures[@]}"
  section 'Alerts firing in the window' "${alerts[@]}"
  printf '\nGenerated %s from Prometheus at %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$PROMETHEUS_URL"
}

if [[ -n $out ]]; then
  check_output
  set -C
  exec 3> "$out" || { check_output; die "Could not create the report file."; }
  report | tee /dev/fd/3
else
  report
fi
