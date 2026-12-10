# Deployment

**Purpose:** Run the Seatly booking stack locally, on DEV Kubernetes and on the PROD K3s node.

**Owns:** Shared Kubernetes definitions, environment overlays and local ingress configuration.

**Talks to:** DEV K3s, the VM's private registry, PROD K3s through an SSM port-forward and ECR.

**Tech:** K3s, Kustomize, PostgreSQL 16 and Redis 7.

**Status:** Implemented — D6-01 (#660600), D8-01 (#660605)

**Requirements:** PLT-MH1-03, PLT-MH2-04, PLT-MH3-01 through PLT-MH3-05.

- [DEV build, push, deploy and verification](kubernetes/overlays/dev/README.md)
- [PROD release, deploy and smoke test](kubernetes/overlays/prod/README.md)
- [Shared workloads, routes, isolation and storage](kubernetes/base/README.md)
- [Local ingress](local/ingress/nginx.conf)

Compose bind-mounts the same PostgreSQL initialization scripts and Redis configuration
that Kustomize packages from `kubernetes/base/config/`. The PROD overlay adds PROD configuration and its own seed Job; PROD secrets come from the node bootstrap.
