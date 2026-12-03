# Monitoring

**Purpose:** Measure customer-facing availability and alert operators when a probe or monitoring path fails.

**Owns:** Scrape configuration, alert rules, and dashboards.

**Talks to:** Scrapes DEV and PROD from DEV, probes the customer entry points, and routes alerts.

**Tech:** Prometheus, Grafana, Alertmanager, and Blackbox Exporter (versions TBD).

**Status:** Not started — planned for Week 3 monitoring and service-level review.

**Requirements:** PLT-MH5-01 through PLT-MH5-03, PLT-MH5-05, PLT-MH5-06.
