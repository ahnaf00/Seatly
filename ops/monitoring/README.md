# Monitoring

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

## Evidence and limits

- Targets, dashboards and access limits: Redmine #660615. Alert firing and resolution by email: Redmine #660616.
- The PROD probe does not verify the certificate, because PROD serves Traefik's self-signed default certificate. It still fails if the answer is not HTTPS. The Kubernetes API certificate is always verified.
- The Redis exporter reaches PROD Redis only from release v1.0.8, which grants the `probe` user `+info`.
- The PROD bootstrap path is proved at the rebuild #660626. The running node ignores user-data changes.
- Prometheus keeps 15 days of data, so an availability report must be run within 15 days.
- The availability reports and the live tunnel-loss test: Redmine #660617.
