# Shared Kubernetes base

**Purpose:** Define the Seatly workloads, internal interfaces and persistence.

**Owns:** Deployments, Services, databases and PVCs, Ingress, NetworkPolicies, migrations and hold cleanup.

**Talks to:** K3s through the environment overlay.

**Tech:** Kustomize and K3s.

**Status:** Implemented — D6-01 (#660600)

**Requirements:** PLT-MH2-04, PLT-MH3-01 through PLT-MH3-05, PLT-MH7-04.

Build and deploy through the [DEV overlay](../overlays/dev/README.md). Its generated
release component substitutes immutable digests for the base image names.
Release Jobs live under `jobs/` so a routine apply cannot start migrations or seeding.

The booking API and singleton relay share an image. The relay uses Recreate and
the production supervisor command. Its runtime publishes the outbox to Redis,
checks worker readiness, and connects to bookings_db. The implemented
`bookings:expire-pending` command is manual. D6-01 schedules only the separate
event inventory command `holds:expire`.

Ingress forwards the five public API prefixes to the owning service on 8080.
For other API paths and management paths it uses event-service's public listener
as the 404 backend. Browser routes go to the web server. Its private nginx
listener proxies `/metrics` to the loopback-only exporter. NetworkPolicies deny
incoming connections to application pods by default and allow the named service
flows. Kubernetes HTTP probes reach the management listeners from the node.

Application containers and the exporter use UID/GID 10001, a read-only root,
a memory-backed temporary directory and no capabilities. The PostgreSQL image
uses 70:70 and Redis uses 999:1000. Each gets a local-path data PVC and a writable
runtime directory for sockets or the generated ACL. Database health probes use
the native clients. Batch completion and deadlines report Job health.

Compose and Kustomize both read `config/postgres-init/` and `config/redis/`.
Their service accounts, database CONNECT permissions and Redis ACL command sets
therefore come from a single source.
