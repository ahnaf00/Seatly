#!/usr/bin/env bash
# Sourced by prod-deploy-ssm.sh: find the running PROD node by its Name tag (#660626).

resolve_prod_instance() {
  local output id_pattern='^i-[0-9a-f]{8,17}$'
  local -a ids
  if ! output=$(timeout 60 aws ec2 describe-instances \
    --filters Name=tag:Name,Values=trainee-30248-seatly-ec2-app-01 Name=instance-state-name,Values=running \
    --query 'Reservations[].Instances[].InstanceId' --output text 2>/dev/null); then
    if [[ ${SEATLY_PROD_INSTANCE:-} =~ $id_pattern ]]; then
      printf '%s\n' 'Node lookup by tag failed; using the configured instance ID.' >&2
      printf '%s\n' "$SEATLY_PROD_INSTANCE"
      return 0
    fi
    printf '%s\n' 'Node lookup by tag failed and SEATLY_PROD_INSTANCE is not set.' >&2
    return 1
  fi

  IFS=' ' read -r -a ids <<< "${output//[[:space:]]/ }"
  case ${#ids[@]} in
    0) printf '%s\n' 'The PROD node is not running.' >&2 ;;
    1)
      if [[ ${ids[0]} =~ $id_pattern ]]; then
        printf '%s\n' "${ids[0]}"
        return 0
      fi
      printf '%s\n' 'Unexpected instance ID format from EC2.' >&2
      ;;
    *) printf '%s\n' 'More than one running PROD node; refusing to deploy.' >&2 ;;
  esac
  return 1
}
