# Deployment

**Purpose:** Define how the same Seatly workloads run in DEV and PROD.

**Owns:** Shared Kubernetes definitions and environment-specific settings.

**Talks to:** K3s in DEV and PROD, applied by the pipeline or during bootstrap.

**Tech:** K3s and Kustomize (versions TBD).

**Status:** Local PostgreSQL bootstrap implemented. Kubernetes deployment is planned for Week 2.

**Requirements:** PLT-MH1-03, PLT-MH2-04, PLT-MH3-01 through PLT-MH3-03.

- [local/](local/) PostgreSQL initialization for the local Compose runtime.
- [kubernetes/](kubernetes/) Shared base and DEV and PROD overlays.

Add environment-specific Kubernetes settings under `kubernetes/overlays/`.
