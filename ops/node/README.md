# Node operations

**Purpose:** Keep the production host able to pull images, load secrets, renew TLS, and upload exports and backups.

**Owns:** Host timer and boot-time task definitions.

**Talks to:** K3s, ECR, SSM Parameter Store, S3, and the Databricks Files API.

**Tech:** systemd and K3s v1.37.3+k3s1.

**Status:** Implemented - D8-01 (#660605) secrets sync, D8-02 (#660606) backup timer.

**Requirements:** PLT-MH3-06, PLT-MH6-01, PLT-MH7-01, PLT-MH7-05, PLT-MH7-07.

The production bootstrap installs these host units and the kubelet credential provider. See [node.sh.tftpl](../../infra/terraform/prod/bootstrap/node.sh.tftpl).

| Host component | When it runs | AWS access and purpose |
| --- | --- | --- |
| `seatly-secrets-sync.service` | Every boot | Uses the node role to load 10 SSM SecureStrings into 7 Kubernetes Secrets. |
| `seatly-backup.timer` / `seatly-backup.service` | Mon-Fri, 17:30 Asia/Dhaka | Assumes the backup role for put-only access to the backup bucket's `daily/` prefix. |
| `ecr-credential-provider` | When the kubelet pulls an ECR image | Uses the node role to authenticate ECR pulls. |
