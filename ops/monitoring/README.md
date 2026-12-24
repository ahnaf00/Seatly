# Monitoring

**Version 1.2 · 24 December 2026** · Clarifies collector permissions, credentials and the dashboard source (#660631).

**Version 1.1 · 17 December 2026** · #660615 (stack), #660616 (alerts) and #660617 (availability report).

**Purpose:** Measure customer-facing availability of DEV and PROD and alert the operator by email when a probe, a target or the PROD path fails.

**Requirements:** PLT-MH5-01, PLT-MH5-02, PLT-MH5-03, PLT-MH5-05 and PLT-MH5-06. PLT-MH5-04 (CloudWatch) is in `infra/terraform/prod`.

## Where it runs

Prometheus, Alertmanager, Blackbox Exporter and Grafana run as Docker containers on the DEV VM (192.168.56.10), outside PROD, so a PROD node failure cannot take the monitoring down with it. `infra/vagrant/provision/50-monitoring.sh` installs them on the first `vagrant up` and on every `vagrant provision`; a second run with no input changes leaves every container as it is.

| Component | Image (`versions.env`, pinned by digest) | Listens on | Memory limit |
| --- | --- | --- | --- |
| Prometheus | `prometheus:v3.17.0` | 127.0.0.1 and 192.168.56.10, port 9090 | 400 MiB |
| Alertmanager | `alertmanager:v0.35.1` | 127.0.0.1 and 192.168.56.10, port 9093 | 64 MiB |
| Blackbox Exporter | `blackbox-exporter:v0.30.0` | 127.0.0.1:9115 only | 48 MiB |
| Grafana | `grafana:13.4.0` | 192.168.56.10:3000 | 512 MiB |

Every container runs on the host network with `--restart always`, no Linux capabilities and `no-new-privileges`. Prometheus, Alertmanager and Blackbox Exporter also run as `nobody` with a read-only root file system. Grafana has no anonymous access and no sign-up. None of these ports is reachable from outside the host-only network, and no metrics endpoint is public (PLT-MH5-06). The Grafana admin password is generated once into `/etc/seatly-monitoring/secrets/grafana-admin` on the VM, readable by root only.

## What it watches

Scrape and rule evaluation interval: 30 s. Blackbox probes: every 60 s.

| Job | Target |
| --- | --- |
| `dev-kubernetes`, `prod-kubernetes` | Seatly services, kube-state-metrics, node, PostgreSQL and Redis exporters, through the Kubernetes API-server proxy with the read-only ServiceAccount `monitoring/prometheus-reader` |
| `dev-traefik`, `prod-traefik` | Traefik metrics through the same proxy |
| `blackbox-dev` | `http://192.168.56.10/` and `/api/events` |
| `blackbox-prod` | `https://prod.seatly.internal/` and `/api/events` |
| `blackbox-prod-internal` | `/` and `/api/events` inside PROD, sent to Grafana Cloud by `seatly-alloy` (see “PROD in Grafana Cloud”) |
| `monitoring-stack` | Prometheus, Alertmanager and Blackbox Exporter themselves |

The cluster side (namespace `monitoring`, exporters, scrape identity, Roles and NetworkPolicies) is in `kubernetes/`: `base/` plus one overlay per environment. The DEV overlay is applied by `50-monitoring.sh`. The PROD overlay is written into the node's user data (`infra/terraform/prod/bootstrap/node.sh.tftpl`) and applied at first boot. After the first deploy, run `seatly-db-monitor seatly-prod` as root on the node (`create-db-monitor.sh` on DEV) to create the read-only `monitor_ro` database role and the exporter Secret.

Dashboards (Grafana folder **Seatly**): **Seatly service health** (choose DEV or PROD) and **Seatly DEV and PROD** (the same panels side by side).

## PROD access

PROD has no open monitoring port. `prod-tunnel.sh` runs in Git Bash on the workstation with the operator's own AWS login and stays open 09:00–18:00 on service days (AS-08). It finds the node by its Name tag, writes the node's address for `prod.seatly.internal` into the Blackbox hosts file in the VM, and opens one Session Manager port-forward to the K3s API (6443) plus an SSH reverse forward, so `127.0.0.1:16443` in the VM reaches PROD. It reconnects after a drop and never prints the instance ID or an IP address.

The PROD scrape token and cluster CA are copied by hand into the ignored `infra/vagrant/.monitoring/prod/` (`token` and `ca.crt`), then `50-monitoring` is run again. Without them the PROD targets stay down and only the configuration syntax is checked. A rebuilt node issues a new token, so copy it again after a rebuild.

## Alerts

Rules are in `prometheus/rules/seatly.yml`, with unit tests in `prometheus/tests/seatly-test.yml`. `50-monitoring.sh` runs `promtool check config`, `promtool check rules`, `promtool test rules` and `amtool check-config` before any container changes.

| Alert | Fires when | For |
| --- | --- | --- |
| `SeatlyUnavailable` | A customer entry point fails its probe | 3 min |
| `SeatlyTargetDown` | A scrape target is down (Blackbox jobs excluded) | 3 min |
| `SeatlyProdTunnelDown` | No PROD target answers through the tunnel | 3 min |
| `SeatlyPodCrashLoop` | CrashLoopBackOff in the last 5 min, or more than 3 restarts in 15 min | — |
| `SeatlyHighMemory` (`cause=node-memory`) | Node memory available below 10 % | 5 min |
| `SeatlyHighMemory` (`cause=oomkilled`) | A container was OOMKilled in the last 15 min | — |

Alertmanager (`alertmanager/alertmanager.yml`) sends firing and resolved messages by email through the SNS topic `trainee-30248-seatly-sns-alerts`, signed with SigV4: there is no SMTP server and no mailbox password. The topic ARN and the publish-only access key are read from the ignored `infra/vagrant/.monitoring/alerts/`. Alerts are grouped by `alertname`, `env` and `service` (wait 30 s, interval 5 min, repeat 4 h). PROD alerts are sent only Monday to Friday 09:10–17:55 Dhaka (03:10–11:55 UTC) and never on 16 or 25 December, because PROD is stopped outside those hours. DEV alerts are never muted. While `SeatlyProdTunnelDown` fires, the single PROD `SeatlyTargetDown` and `SeatlyUnavailable` alerts are held back. It keeps firing for 2 minutes after the tunnel returns (`keep_firing_for`), so targets that answer a few seconds later are not emailed.

## Release probe

`release-probe.sh` checks `/` and `/api/events` every 2 s by default and writes one CSV row per check. Ctrl+C prints and saves a summary.
Run it in the DEV VM with `bash /seatly/ops/monitoring/release-probe.sh prod <file.csv>`.
For PROD, keep `prod-tunnel.sh` running. The probe reads the address from the Blackbox hosts file and never prints it.
The CSV adds release evidence between the one-minute Blackbox probes (#660613).

## Availability report

`sli-report.sh` reports the availability SLI against the 99 % SLO for one day or a range of up to 15 days. It counts the scheduled one-minute probes of `/` and `/api/events` in the service window (Monday to Friday, 09:10–17:55 Dhaka, not on 16 or 25 December), with the numerator, the denominator, missing samples, failed probes and the alerts that fired.
Run it in the DEV VM after the window has closed, with `bash /seatly/ops/monitoring/sli-report.sh prod <YYYY-MM-DD>[..YYYY-MM-DD] [report.txt]`.
The definition and the procedure for gaps are in the runbook, `docs/06-runbook.md`.

## PROD in Grafana Cloud (v1.0.13)

Jenkins releases Deployment `seatly-alloy` in `seatly-prod` with the application. It uses one replica, Recreate and ServiceAccount `seatly-alloy`. See `deploy/kubernetes/overlays/prod/alloy.yaml` and `deploy/kubernetes/overlays/prod/config.alloy` (ConfigMap `seatly-alloy-config`). The container runs as UID 473 with a read-only root filesystem and all capabilities dropped. Requests are 50m/150Mi and limits are 500m/250Mi.

Every release adds the `seatly/revision` label and rolls Alloy. `prod-apply.sh` rejects an Alloy image without a digest, waits up to 3 minutes for rollout and records the pod in the deploy evidence.

The PROD monitoring overlay includes the ServiceAccount and read permissions. The owner supplies the Secret separately. In `kubernetes/overlays/prod/alloy-reader.yaml`, `seatly-alloy-reader` binds Role `prometheus-reader` in `seatly-prod` and `monitoring`. In `kube-system`, `seatly-alloy-reader-traefik` binds Role `prometheus-reader-traefik`. These metrics bindings use existing Roles. A separate Role and RoleBinding, `seatly-alloy-logs`, allow read access to pods and pod logs only in `seatly-prod`.

Secret `seatly-grafana-cloud` in `seatly-prod` has keys `GRAFANA_CLOUD_REMOTE_WRITE_URL`, `GRAFANA_CLOUD_USERNAME` and `GRAFANA_CLOUD_WRITE_TOKEN`. Logs require three more keys in the same Secret, `GRAFANA_CLOUD_LOKI_URL`, `GRAFANA_CLOUD_LOKI_USERNAME` and `GRAFANA_CLOUD_LOKI_WRITE_TOKEN`. On 24 December 2026 the owner revokes both PROD write tokens. Use local Grafana, the tunnel and Alertmanager after that.

All series carry `env=prod` and `owner=trainee-30248`.

- `prod-kubernetes` scrapes services and exporters in `seatly-prod` and `monitoring` through the API-server proxy.
- `prod-traefik` scrapes Traefik.
- `blackbox-prod-internal` uses the embedded Blackbox probe for `/` and `/api/events` through the Traefik Service inside PROD. Labels are `entry=home|events`, `instance=https://prod.seatly.internal/...` and `vantage=internal`.

Only the 38 metric names in `config.alloy` are sent. DEV measured about 533 series. The free tier allows 10,000 active series and keeps 14 days of data.

Use revision `897740d` for both hosted dashboards. In Grafana Cloud, use **Dashboards → New → Import** to import `cloud/seatly-service-health-cloud.json` into folder `Seatly PROD`. Select hosted Prometheus for PROD and the VM’s Prometheus for **DEV data source**. The dashboard compares node health, workloads, traffic and alerts side by side. The DEV column requires the VM to be running and shows probes from the VM. The PROD column shows in-cluster probes, with service details, booking flow, platform health, monitoring, scheduled jobs and deployments in collapsed rows below.

**Logs (v1.0.14).** Alloy sends filtered application logs from all six PROD services to Grafana Cloud Logs. It drops non-JSON lines and health, readiness and metrics requests, then masks emails, IP addresses, tokens and long numbers before sending. On import, select the Grafana Cloud Logs data source for **PROD logs data source**. CloudWatch remains the 7-day store of record, and Grafana Cloud keeps a copy for 14 days (ADR 0005, with node steps under “PROD collector (Grafana Cloud)” in `docs/06-runbook.md`).

**Uptime (after v1.0.14).** The separate dashboard `cloud/seatly-uptime-cloud.json` shows DEV and PROD status, availability while running, time running, an up/down timeline and a stop and start history. It uses existing probe, node and container metrics. Grey STOPPED means no samples arrived, as during scheduled PROD stops. The running-time view excludes gaps. Check the node history before calling a gap a stop. The official external SLI counts missing scheduled probes as failures. Stop times are estimates within about 5 minutes. On import, select the same PROD and DEV metrics data sources as the main dashboard.

Grafana-managed rules in `Seatly PROD` use the hosted Prometheus data source and run every 30 s.

| Rule | Query | Condition | Pending | Labels |
| --- | --- | --- | --- | --- |
| `SeatlyUnavailable` | `probe_success{env="prod",job="blackbox-prod-internal"}` | below 1 | 3m | severity=critical; no data → Alerting |
| `SeatlyTargetDown` | `up{env="prod",job=~"prod-kubernetes\|prod-traefik"}` | below 1 | 3m | severity=warning |
| `SeatlyProdTelemetryDown` | `sum(up{env="prod",job=~"prod-kubernetes\|prod-traefik"}) or vector(0)` | below 1 | 3m, keep firing 2m | severity=critical, env=prod, service=prod-telemetry; no data → Alerting |
| `SeatlyPodCrashLoop` | `label_replace(max by (env, namespace, pod, container) (max_over_time(kube_pod_container_status_waiting_reason{env="prod",reason="CrashLoopBackOff"}[5m])) == 1 or max by (env, namespace, pod, container) (max_over_time(kube_pod_container_status_restarts_total{env="prod"}[15m]) - min_over_time(kube_pod_container_status_restarts_total{env="prod"}[15m])) > 3, "service", "$1", "container", "(.+)")` | above 0 | 0s | severity=warning; no data → Normal |
| `SeatlyHighMemory` (node) | `node_memory_MemAvailable_bytes{env="prod"} / node_memory_MemTotal_bytes{env="prod"}` | below 0.10 | 5m | severity=warning, cause=node-memory |
| `SeatlyHighMemory` (OOM) | `label_replace(max by (env, namespace, pod, container) (kube_pod_container_status_last_terminated_reason{env="prod",reason="OOMKilled"}) == 1 and on (env, namespace, pod, container) time() - kube_pod_container_status_last_terminated_timestamp{env="prod"} < 900, "service", "$1", "container", "(.+)")` | above 0 | 0s | severity=warning, cause=oomkilled; no data → Normal |

The `env=prod` child policy routes to `seatly-cloud-email` and groups by `alertname`, `env` and `service`. Group wait is 30s, group interval 5m and repeat interval 4h. The active interval `seatly-prod-hours` is Monday to Friday 09:10–17:55 Asia/Dhaka. The mute interval `seatly-holidays` covers 16 and 25 December.

The DEV stack, tunnel and Alertmanager remain the fallback. The outside probe `blackbox-prod` from the DEV VM remains the official availability SLI. The internal probe cannot verify public DNS or routing. Never include it in the SLI numerator.

To stop Alloy without a release, run `sudo k3s kubectl -n seatly-prod scale deployment/seatly-alloy --replicas=0` on the node. The next release restores one replica.

## Evidence and limits

- Targets, dashboards and access limits: Redmine #660615. Alert firing and resolution by email: Redmine #660616.
- The PROD probe does not verify the certificate, because PROD serves Traefik's self-signed default certificate. It still fails if the answer is not HTTPS. The Kubernetes API certificate is always verified.
- The Redis exporter reaches PROD Redis only from release v1.0.8, which grants the `probe` user `+info`.
- The PROD bootstrap path is proved at the rebuild #660626. The running node ignores user-data changes.
- Prometheus keeps 15 days of data, so an availability report must be run within 15 days.
- The availability reports and the live tunnel-loss test: Redmine #660617.
