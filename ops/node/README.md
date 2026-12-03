# Node operations

**Purpose:** Keep the production host able to pull images, load secrets, renew TLS, and upload exports and backups.

**Owns:** Host timer and boot-time task definitions.

**Talks to:** K3s, ECR, SSM Parameter Store, S3, and the Databricks Files API.

**Tech:** systemd and K3s (versions TBD).

**Status:** Not started — planned for Week 2 PROD startup and scheduled operations.

**Requirements:** PLT-MH3-06, PLT-MH6-01, PLT-MH7-01, PLT-MH7-05, PLT-MH7-07.
