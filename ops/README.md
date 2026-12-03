# Operations

**Purpose:** Monitor customer availability, protect booking data, and recover service after failures.

**Owns:** Monitoring definitions, recovery procedures, and host operations.

**Talks to:** DEV monitoring, PROD host timers, application stores, and AWS services.

**Tech:** Prometheus, Grafana, Alertmanager, Blackbox Exporter, and systemd (versions TBD).

**Status:** Not started — planned for Week 2 node operations through Week 4 recovery drills.

**Requirements:** PLT-MH5-01, PLT-MH6-01 through PLT-MH6-04, PLT-MH7-07.

- [monitoring/](monitoring/) Metrics, probes, dashboards, and alerts.
- [recovery/](recovery/) Backup, restore, and recovery drills.
- [node/](node/) Host timers and boot-time tasks.

Add a folder for a distinct operational responsibility.
