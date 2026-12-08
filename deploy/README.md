# Deployment

**Purpose:** Run the Seatly booking stack locally and on DEV Kubernetes.

**Owns:** Shared Kubernetes definitions, environment overlays and local ingress configuration.

**Talks to:** DEV K3s and the VM's private registry.

**Tech:** K3s, Kustomize, PostgreSQL 16 and Redis 7.

**Status:** Implemented — D6-01 (#660600)

**Requirements:** PLT-MH1-03, PLT-MH2-04, PLT-MH3-01 through PLT-MH3-05.

- [DEV build, push, deploy and verification](kubernetes/overlays/dev/README.md)
- [Shared workloads, routes, isolation and storage](kubernetes/base/README.md)
- [Local ingress](local/ingress/nginx.conf)

Compose bind-mounts the same PostgreSQL initialization scripts and Redis configuration
that Kustomize packages from `kubernetes/base/config/`. The PROD overlay belongs to D8-01.
