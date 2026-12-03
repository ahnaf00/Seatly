# Infrastructure

**Purpose:** Provision the local DEV machine and AWS resources for PROD.

**Owns:** Infrastructure definitions and Terraform state.

**Talks to:** Vagrant provisions DEV and Terraform provisions AWS.

**Tech:** Vagrant, VirtualBox, and Terraform with an S3 backend (exact versions TBD).

**Status:** Not started — planned for Week 1 state bootstrap and Week 2 environments.

**Requirements:** PLT-MH1-01, PLT-MH1-02, PLT-MH2-01 through PLT-MH2-03.

- [vagrant/](vagrant/) Local DEV machine.
- [terraform/](terraform/) AWS state bootstrap and PROD resources.

Add a folder for a distinct provisioning responsibility.
