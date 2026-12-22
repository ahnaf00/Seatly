# Node operations

**Purpose:** Keep the production host able to pull images, load secrets, renew TLS, and upload exports and backups.

**Owns:** Host timer and boot-time task definitions.

**Talks to:** K3s, ECR, SSM Parameter Store, S3, and the Databricks Files API.

**Tech:** systemd and K3s v1.37.3+k3s1.

**Status:** Implemented - D8-01 (#660605) secrets sync, D8-02 (#660606) backup timer.

**Requirements:** PLT-MH3-06, PLT-MH6-01, PLT-MH7-01, PLT-MH7-05, PLT-MH7-07.

The table covers the bootstrap definitions. Released `v1.0-final` / `v1.0.11` uses manual export. The unreleased branch units were installed and tested on PROD on 22 Dec 2026. See [node.sh.tftpl](../../infra/terraform/prod/bootstrap/node.sh.tftpl).

| Host component | When it runs | AWS access and purpose |
| --- | --- | --- |
| `seatly-secrets-sync.service` | Every boot | Uses the node role to load 11 application SecureStrings into 8 Kubernetes Secrets on the Option 2 branch. |
| `seatly-backup.timer` / `seatly-backup.service` | Mon-Fri, 17:30 Asia/Dhaka | Assumes the backup role for put-only access to the backup bucket's `daily/` prefix. |
| `seatly-export.timer` / `seatly-export.service` | Mon-Fri, 16:50 Asia/Dhaka when enabled | Branch bootstrap stages the units. The host assumes the export role and dispatches the node-local spool. |
| `ecr-credential-provider` | When the kubelet pulls an ECR image | Uses the node role to authenticate ECR pulls. |

## Option 2 host export (owner install)

The weekday timer checks the spool at 16:50 Asia/Dhaka. It runs as UID/GID 10001 so the extractor can read the replacement journal, which has mode 0600. The dispatcher takes an exclusive spool lock. Its 900-second export-role session covers S3 verification and decryption of the workspace token in SSM. A failed service exits nonzero and logs a generic failure. The next invocation resumes from disk.

The Option 2 branch adds node-to-export role assumption and retains the owner's MFA trust. The [PROD activation procedure](../../infra/terraform/prod/README.md#option-2-on-prod) ran on 22 Dec 2026 and includes rollback steps.

On an already running node, use an owner Session Manager shell and a trusted copy of this repository with Linux line endings. Run these steps from its root when installation is authorized.

1. Run `sudo bash ops/node/install-export.sh install`. This creates the `seatly-export` system user and group (UID/GID 10001) and installs the runner, Python modules, units and a mode-0600 configuration template. Reinstallation preserves the filled configuration. For an update, disable the timer and let any active service finish first.
2. Run `sudo apt-get update && sudo apt-get install -y python3.12-venv` before creating the venv with `sudo python3 -m venv /opt/seatly-export/venv`. Using a wheelhouse prepared for the node's Python and architecture, run `sudo /opt/seatly-export/venv/bin/pip install --no-index --find-links /path/to/wheelhouse -r data/export/requirements.txt`. The service needs Bash, flock and Python with the exporter dependencies, including boto3 for role assumption.
   On 22 Dec, the PROD install used pip with the pinned versions from PyPI in place of the wheelhouse.
3. Use `sudoedit /etc/seatly/export.env` to replace the placeholders privately. Supply the export role, region, versioned raw bucket, token SecureString path, workspace origin, deployed `seatly_w1_smoke` job ID and its configured volume root. Supply a node-reachable booking database endpoint and the `export_ro` password. The node identity needs permission to assume the export role, and that role needs raw object put/head and token decryption access. The workspace identity needs Files API access to the volume and permission to run the job.
4. Ensure the configured spool exists on the extractor's node and UID/GID 10001 can traverse and write it. On a fresh node using the default path, run `sudo install -d -m 0700 -o 10001 -g 10001 /var/lib/seatly-export/spool`. Keep the timer disabled for the one-off extraction and dispatch test in the activation procedure. After a successful reporting run, unsuspend the CronJob and enable scheduling with `sudo systemctl enable --now seatly-export.timer` and inspect the next fire time with `systemctl list-timers seatly-export.timer`.
5. Disable scheduling with `sudo bash ops/node/install-export.sh disable`. An in-progress service can finish. After correcting a failure, `sudo systemctl start seatly-export.service` retries the pending work.

For a DEV foreground check, explicitly set `ASSUME_ROLE_ARN` to an empty string and invoke `/usr/local/sbin/seatly-export-run` with the other settings exported privately in the caller's environment. Use a caller with access to the spool as its owner and current DEV credentials (for example, an MFA session). A systemd service gets its own environment and does not inherit an interactive session. Keep the credentials off the spool.
