# 0005 — Monitoring outside PROD

**Version 1.1 · 23 December 2026** · Adds the PROD collector for Grafana Cloud in v1.0.13 (#660630).

**Version 1.0 · 17 December 2026**

**Status:** Accepted. Proposed in the technical specification (v1, design), built 15 December 2026 (#660615, #660616), recorded 17 December 2026 (#660617). This is DR-4 in the technical specification. Amended 23 December 2026 (v1.0.13), see Update below.

## Context

PROD runs K3s on a single EC2 node. A collector on that node would use PROD memory and would fail with the node, leaving it unable to report the outage.

Seatly needs monitoring in both environments. A failed service probe and a loss of monitoring through a tunnel or collector failure need separate alerts (NFR-OBS-02). Scheduled probes measure service availability as an SLI (NFR-AVL-01, PLT-MH5-05).

## Decision

- **Placement:** `infra/vagrant/provision/50-monitoring.sh` starts Prometheus, Alertmanager, Blackbox Exporter and Grafana as plain containers on the DEV VM, outside both K3s clusters. `ops/monitoring/versions.env` pins the versions and image digests.
- **Metrics:** Prometheus scrapes DEV directly. On the workstation, `prod-tunnel.sh` opens a Session Manager tunnel that the DEV VM reaches on loopback port 16443. Prometheus uses a read-only ServiceAccount to scrape PROD Kubernetes and Traefik metrics through the API-server proxy. PROD needs no open metrics port (PLT-MH5-06).
- **Availability:** Blackbox Exporter probes `/` and `/api/events` in both environments every 60 seconds. The PROD probes reach the public HTTPS entry point independently of the tunnel. Successful probes divided by scheduled probes in the service window give the availability SLI.
- **Alerts:** `SeatlyUnavailable` reports a failed probe and `SeatlyTargetDown` reports a failed scrape. If no PROD target answers through the tunnel for 3 minutes, `SeatlyProdTunnelDown` fires. The rules also cover pod restarts and memory with `SeatlyPodCrashLoop` and `SeatlyHighMemory`.
- **Notification:** Alertmanager sends firing and resolved messages by email through Amazon SNS. While the tunnel alert fires, it holds back individual PROD `SeatlyTargetDown` and `SeatlyUnavailable` alerts. It sends PROD alerts only Monday to Friday from 09:10 to 17:55 Asia/Dhaka, excluding 16 and 25 December, so planned stops do not send false alarms.
- **Host alarms:** CloudWatch monitors the PROD instance's system status check, CPU utilisation and CPU surplus credits charged. The system status alarm has the EC2 recover action. All three alarms send email through the same SNS topic even when the DEV VM or the tunnel is down.

## Alternatives considered

- **Collector inside PROD:** it would fail with the only node and use PROD memory.
- **CloudWatch only:** it covers the host. Watching service readiness, pod restarts, database and Redis health and the browse probe would need more agents and add cost.
- **A hosted service such as Datadog:** it is a paid service and needs an agent and an outbound key on PROD.
- **Monitoring inside the DEV K3s cluster:** a broken DEV cluster or DEV release would also stop monitoring. The stack would compete with DEV workloads for cluster resources.

## Consequences

- The DEV VM, workstation and tunnel must run for the whole service window (AS-08). Record each gap as an instrumentation incident. Otherwise the missing probes count as failures in the SLI.
- PROD Kubernetes metrics are available only while the tunnel runs. A lost tunnel raises `SeatlyProdTunnelDown`.
- The PROD probe skips certificate verification because PROD serves Traefik's self-signed default certificate.
- After a PROD node rebuild, the scrape token must be copied again.
- If the DEV VM goes down, only the CloudWatch alarms remain. Tests never force the system status alarm because its recover action would restart the PROD node.

## Update, 23 December 2026 (v1.0.13)

- **Collector:** Deployment `seatly-alloy` (Grafana Alloy `v1.23.0`, pinned by digest) runs one replica in `seatly-prod` and requests 50m CPU and 150Mi memory. It scrapes PROD through the API-server proxy and sends only the 38 metric names allowed in `config.alloy` to hosted Prometheus in Grafana Cloud. The free tier allows 10,000 active series and keeps 14 days of data.
- **Node failure:** The collector still fails with the node. The hosted rule `SeatlyProdTelemetryDown` fires when PROD data stops for 3 minutes, so the outage is reported from outside PROD.
- **Alerts:** Six Grafana-managed rules send firing and resolved emails Monday to Friday from 09:10 to 17:55 Asia/Dhaka, excluding 16 and 25 December. The DEV VM no longer has to run for PROD alerts.
- **Unchanged:** The DEV stack, tunnel, Alertmanager and CloudWatch alarms stay as the fallback. The outside probe from the DEV VM stays the official availability SLI. The internal probe never counts towards it.
- **Evidence:** On 23 December Alloy was stopped and three firing and three resolved emails arrived. With the DEV VM halted, PROD data continued without a gap. See `docs/09-release-declaration.md`, “v1.0.13 release (PROD monitoring in Grafana Cloud)”, and `ops/monitoring/README.md`, “PROD in Grafana Cloud (v1.0.13)”.

## Evidence

- **Both environments visible:** on 15 December all DEV and PROD targets were up. The "Seatly DEV and PROD" dashboard showed both environments side by side (#660615).
- **Alert and recovery:** on 15 December the DEV web deployment was scaled to 0 from 19:22 to 19:33 Asia/Dhaka. `SeatlyUnavailable` and `SeatlyTargetDown` fired after 3 minutes. Both the firing and resolved emails arrived through Alertmanager and SNS (#660616).
- **Rules:** the promtool unit tests in `ops/monitoring/prometheus/tests/seatly-test.yml` cover every rule, including `SeatlyProdTunnelDown` (#660616).
- **Independent notification:** a test of the CloudWatch CPU alarm delivered its email through SNS (#660616).
- **Availability and tunnel loss:** the SLI report (`ops/monitoring/sli-report.sh`) and the live tunnel-loss test are on #660617.

The screenshots and logs are on tickets #660615, #660616 and #660617.
