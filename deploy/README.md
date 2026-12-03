# Deployment

**Purpose:** Define how the same Seatly workloads run in DEV and PROD.

**Owns:** Shared Kubernetes definitions and environment-specific settings.

**Talks to:** K3s in DEV and PROD, applied by the pipeline or during bootstrap.

**Tech:** K3s and Kustomize (versions TBD).

**Status:** Not started — planned for Week 2 platform deployment.

**Requirements:** PLT-MH1-03, PLT-MH2-04, PLT-MH3-01 through PLT-MH3-03.

- [kubernetes/](kubernetes/) Shared base and DEV and PROD overlays.

Add environment-specific Kubernetes settings under `kubernetes/overlays/`.
