# Operations

**Purpose:** Monitor customer availability, protect booking data, and recover service after failures.

**Owns:** Monitoring definitions, recovery procedures, and host operations.

**Talks to:** DEV monitoring, PROD host timers, application stores, and AWS services.

**Tech:** Prometheus 3.17.0, Grafana 13.4.0, Alertmanager 0.35.1, Blackbox Exporter 0.30.0, Alloy 1.23.0, systemd and the AWS CLI v2.

**Status:** Monitoring, daily backup and weekday export are in place. Recovery drills passed on 21 December and the PROD rebuild passed on 22 December 2026.

**Requirements:** PLT-MH5-01, PLT-MH6-01 through PLT-MH6-04, PLT-MH7-07.

- [monitoring/](monitoring/) Metrics, probes, dashboards, and alerts.
- [recovery/](recovery/) Backup, restore, and recovery drills.
- [node/](node/) Host timers and boot-time tasks.

Add a folder for a distinct operational responsibility.
