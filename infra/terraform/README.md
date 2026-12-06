# Terraform

**Purpose:** Provision the remote state backend and production infrastructure from code.

**Owns:** AWS infrastructure definitions and remote state.

**Talks to:** Amazon S3 for state and AWS APIs for resource provisioning.

**Tech:** Terraform >= 1.10, AWS provider 6.25.x and native S3 lockfiles.

**Status:** Week 1 smoke path.

**Requirements:** PLT-MH2-02, PLT-MH2-03, PLT-MH2-05.

- [bootstrap/](bootstrap/) One-time remote state setup.
- [prod/](prod/) Production AWS resources.

Add a root only when it has a distinct provisioning scope.

Start with the [state bootstrap](bootstrap/) and migrate its state before planning the [production data resources](prod/). To check formatting from the repository root, run `terraform fmt -check -recursive infra/terraform`.
