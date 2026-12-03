# Terraform

**Purpose:** Provision the remote state backend and production infrastructure from code.

**Owns:** AWS infrastructure definitions and remote state.

**Talks to:** Amazon S3 for state and AWS APIs for resource provisioning.

**Tech:** Terraform 1.x with an S3 backend (exact version TBD).

**Status:** Not started — planned for Week 1 state bootstrap and Week 2 PROD platform.

**Requirements:** PLT-MH2-02, PLT-MH2-03, PLT-MH2-05.

- [bootstrap/](bootstrap/) One-time remote state setup.
- [prod/](prod/) Production AWS resources.

Add a root only when it has a distinct provisioning scope.
