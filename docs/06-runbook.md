# Seatly operations runbook

**Version 0.9 · 24 December 2026** · Adds the PROD setup guide and the step-by-step run guide with commands, expected results and troubleshooting, and groups the contents by task (#660632).

**Version 0.8 · 24 December 2026** · Adds the handover state, prerequisites, escalation contacts and contents, and records the frozen release and second cost check (#660631).

**Version 0.7 · 24 December 2026** · Adds the hosted alert procedure, collector access checks and the freeze cut-off (#660631).

**Version 0.6 · 22 December 2026** · Clarifies the startup and clean-up dates (#660630).

**Version 0.5 · 22 December 2026** · Records the full PROD rebuild result (#660629).

**Version 0.4 · 21 December 2026** · Adds start, stop, release, rollback and rebuild procedures, alert actions and pre-run checklists (#660629).

**Version 0.3 · 21 December 2026** · Adds the same-workspace reporting rebuild and both failure emails (#660623).

**Purpose:** Let an operator who has never seen Seatly run it, measure it and recover it.

## Contents

**Start here**

- [Before you start](#before-you-start)
- [State at handover (24 December 2026)](#state-at-handover-24-december-2026)
- [At a glance](#at-a-glance)

**[Set up PROD from scratch](#set-up-prod-from-scratch)** (once, before first use)

- [1. Check the prerequisites](#1-check-the-prerequisites)
- [2. Create the state backend](#2-create-the-state-backend)
- [3. Prepare the inputs](#3-prepare-the-inputs)
- [4. Plan and apply PROD](#4-plan-and-apply-prod)
- [5. Verify the node](#5-verify-the-node)
- [6. Connect Jenkins](#6-connect-jenkins)
- [7. Release the application](#7-release-the-application)
- [8. Connect monitoring](#8-connect-monitoring)
- [9. Verify the power schedule and backup](#9-verify-the-power-schedule-and-backup)
- [10. Add the automatic export (optional)](#10-add-the-automatic-export-optional)

**[Run the project step by step](#run-the-project-step-by-step)** (every service day)

- [0. Plan the day](#0-plan-the-day)
- [1. Prepare the laptop](#1-prepare-the-laptop)
- [2. Start DEV](#2-start-dev)
- [3. Confirm PROD is running](#3-confirm-prod-is-running)
- [4. Open the monitoring tunnel](#4-open-the-monitoring-tunnel)
- [5. Check pods and digests](#5-check-pods-and-digests)
- [6. Make one synthetic booking](#6-make-one-synthetic-booking)
- [7. Check local monitoring](#7-check-local-monitoring)
- [8. Check the last report](#8-check-the-last-report)
- [9. Show the recorded evidence](#9-show-the-recorded-evidence)
- [10. Troubleshoot](#10-troubleshoot)
- [11. Finish the service day](#11-finish-the-service-day)
- [Checklist before showing the system](#checklist-before-showing-the-system)

**Operations reference**

- [Start and stop DEV](#start-and-stop-dev)
- [Start and stop PROD](#start-and-stop-prod)
- [Start and check the monitoring tunnel](#start-and-check-the-monitoring-tunnel)
- [PROD collector (Grafana Cloud)](#prod-collector-grafana-cloud)
- [Deploy a release](#deploy-a-release)
- [Roll back a release](#roll-back-a-release)
- [Backup, restore and node rebuild](#backup-restore-and-node-rebuild)
- [Secret rotation](#secret-rotation)
- [Service level](#service-level)
- [Action for each alert](#action-for-each-alert)
- [Reporting re-run, backfill and rebuild](#reporting-re-run-backfill-and-rebuild)

**Handover**

- [Clean-up at handover](#clean-up-at-handover)

## Before you start

**Tools.** See [Required local tools](../README.md#required-local-tools).

**Access.** Ask the project owner for an AWS MFA provisioning profile with the Session Manager plugin, Jenkins admin access on DEV and access to Grafana Cloud, the Databricks reporting workspace and the Redmine project. Secrets are never stored in this repository. Read them from the agreed secret store when a step calls for them.

**Escalation.** Contact Ahnaf Anan, project owner and engineering lead, on the Redmine issue for the current checkpoint. Use #660631 for the freeze, #660632 for the system run-through and #660634 for clean-up. Record what you saw, the time in Dhaka and UTC and what you already tried.

| Placeholder | Meaning |
| --- | --- |
| `<node>` | Current PROD address. |
| `<power-function>` | Deployed power function named by the `power_function` local in `infra/terraform/prod/schedule.tf`. |
| `<power-log-group>` | Log group of `aws_cloudwatch_log_group.power` in the same file. |
| `<backup-prefix>` | S3 prefix of the dated backup set to restore. |

Do not copy the deployed names or address into tickets or documents.

## State at handover (24 December 2026)

| Item | Position |
| --- | --- |
| Release | PROD runs [`v1.0.14` at `419c200`](09-release-declaration.md#versions-and-digests-in-prod). `v1.0-final` points to the same commit. Build 70 was the last release. |
| Sign-off | At 11:32 Dhaka Ahnaf Anan accepted the release with the remaining issues in “Known issues” and “Follow-up”. Show recorded evidence only. Make no live change. Keep the Jenkins release key `Inactive` until a new release is approved. |
| Planned shutdown | At 14:30 Dhaka on 24 December 2026 the owner will revoke both Grafana Cloud PROD write tokens (metrics and logs), set the Jenkins release access key to `Inactive`, take the backup, stop PROD, verify it has stopped and then halt the DEV VM. |
| Evidence | Record actual times and results on Redmine #660631 and the `CP4_Evidence` wiki page. Post the final note on #660631 before 17:00 Dhaka. The repository freezes when this change merges. |
| Monitoring | After token revocation use local Grafana and Alertmanager for PROD. |
| Next start | The weekday scheduler skips 25 December and starts PROD on Monday 28 December 2026 at 09:00 Dhaka. Start DEV first with `vagrant up` in `infra/vagrant`, then follow [Run the project step by step](#run-the-project-step-by-step). |

## At a glance

| Environment | What runs there | How to reach it | Normal hours (Dhaka) |
| --- | --- | --- | --- |
| DEV | K3s application, registry, Jenkins and monitoring on one VirtualBox VM | From Windows, browse `http://localhost:8180` (check `vagrant port`). On the host-only network, use `http://192.168.56.10:8081` for Jenkins, port 9090 for Prometheus and port 3000 for Grafana. | On demand. Keep DEV awake throughout PROD monitoring. |
| PROD | Application, PostgreSQL and Redis on one EC2 K3s node | From an approved workstation, browse `https://<node>/` at the current PROD address. Use Session Manager for a node shell. | Monday to Friday, 09:00–18:00, except 16 and 25 December. Backup at 17:30. |
| Reporting | Daily sales job, private Volume and Silver and Gold tables | In the reporting workspace, open Jobs → `seatly_w1_smoke`. | Per export batch. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. See the [weekday schedule and retry steps](option2-auto-export.md) and the [release record](09-release-declaration.md#v1012-release-automatic-export). |

## Set up PROD from scratch

Use this section only to build PROD in a new account or after the handover clean-up. It creates billable AWS resources and changes the live system. **Do not run it during the freeze or while the current PROD is serving.** Get the owner's written approval on Redmine before each `apply`.

| Stage | What it creates | Time |
| --- | --- | --- |
| [1. Check the prerequisites](#1-check-the-prerequisites) | Nothing | 15 min |
| [2. Create the state backend](#2-create-the-state-backend) | Encrypted, versioned S3 bucket for Terraform state | 10 min |
| [3. Prepare the inputs](#3-prepare-the-inputs) | Two private input files | 15 min |
| [4. Plan and apply PROD](#4-plan-and-apply-prod) | Network, IAM, secrets, ECR, buckets, EC2 node, alarms and power schedule | 20–30 min |
| [5. Verify the node](#5-verify-the-node) | Nothing | 10 min |
| [6. Connect Jenkins](#6-connect-jenkins) | CI access key and two Jenkins credentials | 10 min |
| [7. Release the application](#7-release-the-application) | Seatly workloads in `seatly-prod` | 20–30 min |
| [8. Connect monitoring](#8-connect-monitoring) | PROD targets in local Prometheus | 10 min |
| [9. Verify the power schedule and backup](#9-verify-the-power-schedule-and-backup) | Nothing | 30 min |
| [10. Add the automatic export (optional)](#10-add-the-automatic-export-optional) | Export job and host timer | 1 h |

### 1. Check the prerequisites

- Tools from [Required local tools](../README.md#required-local-tools): PowerShell 7, Git Bash, Terraform 1.11 or later, AWS CLI v2 with the Session Manager plugin, kubectl and Python 3.
- An AWS MFA provisioning profile with access to `ap-southeast-1`, and your approved client IPv4 address.
- DEV running with a release that passed all Jenkins gates. PROD takes its images from DEV. See [Start and stop DEV](#start-and-stop-dev).
- A private terminal with history and logging off for every step that handles a secret.

Run every PowerShell block from the **repository root**.

### 2. Create the state backend

**Skip this stage if the state bucket already exists.** Plan, review, then apply after approval.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap validate
terraform -chdir=infra/terraform/bootstrap plan -out=terraform.tfstate.bootstrap-plan
terraform -chdir=infra/terraform/bootstrap apply terraform.tfstate.bootstrap-plan
```

Wait a minute for S3 versioning to take effect. Then move the bootstrap state into the new bucket and confirm the prompt.

```powershell
Copy-Item infra/terraform/bootstrap/backend.tf.example infra/terraform/bootstrap/backend.tf
terraform -chdir=infra/terraform/bootstrap init -migrate-state
```

**Expect** the bucket with AES-256 encryption, versioning and all public access blocked. Details: `infra/terraform/bootstrap/README.md`.

### 3. Prepare the inputs

Copy the two templates. Existing files are kept.

```powershell
if (!(Test-Path infra/terraform/prod/terraform.tfvars)) {
    Copy-Item infra/terraform/prod/terraform.tfvars.example infra/terraform/prod/terraform.tfvars
}
if (!(Test-Path infra/terraform/prod/secrets.tfvars)) {
    Copy-Item infra/terraform/prod/secrets.tfvars.example infra/terraform/prod/secrets.tfvars
}
```

1. In `terraform.tfvars`, set `region = "ap-southeast-1"`, `trainee_principal_arn` to your assigned IAM user, `allowed_ingress_cidrs` to your approved client addresses (`<your-ip>/32`), `secrets_version = 1` and `alert_email` to the address that receives alarms. Optional: `start_hour_dhaka` and `stop_hour_dhaka` (default 09:00–18:00) and `holidays`, the Dhaka dates to skip.
2. In `secrets.tfvars` (git-ignored), fill all application values with fresh PROD values. Generate each password, API token or HMAC key separately, and each Laravel app key with the `base64:` prefix:

   ```sh
   openssl rand -hex 32
   echo "base64:$(openssl rand -base64 32)"
   ```

3. Set `databricks_token` to the reporting workspace token from the owner's secure copy, and `EXPORT_DB_PASSWORD` if you will add the export in stage 10.

Never commit, paste or share either file.

### 4. Plan and apply PROD

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
$env:AWS_REGION = 'ap-southeast-1'
terraform -chdir=infra/terraform/prod init -reconfigure -lockfile=readonly
if ($LASTEXITCODE -ne 0) { throw 'Backend initialization failed.' }
terraform -chdir=infra/terraform/prod validate
terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.prod-plan'
if ($LASTEXITCODE -ne 0) { throw 'Planning failed.' }
terraform -chdir=infra/terraform/prod show terraform.tfstate.prod-plan
```

**Review the plan.** On a fresh setup it only adds resources: the VPC, public subnet and security group, the node, backup, pipeline, export and power roles, the CI and alert users, the SSM SecureStrings, six ECR repositories with lifecycle policies, the raw and backup buckets, the launch template and EC2 node, the CloudWatch log groups and alarms, the SNS alert topic and the power Lambda with its start and stop rules. **Stop if anything would be changed or destroyed.**

After approval, apply the saved plan in the same window.

```powershell
terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.prod-plan
if ($LASTEXITCODE -ne 0) { throw 'Apply failed. Review the error and state before retrying.' }
$instance = terraform -chdir=infra/terraform/prod output -raw instance_id
```

**If it fails** with AccessDenied, check the Owner tag, name prefix, instance type and role boundary, then report the exact AWS error. To check that no secret value was stored in state, run "Verify the state and exporter" in `infra/terraform/prod/README.md`.

### 5. Verify the node

In the same window, wait for the node and Session Manager.

```powershell
aws ec2 wait instance-status-ok --instance-ids $instance
aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$instance" --query 'InstanceInformationList[].PingStatus' --output text
aws ssm start-session --target $instance
```

When it shows `Online`, the last command opens a node shell. Inside it run:

```sh
sudo cloud-init status --wait
sudo systemctl is-active k3s seatly-backup.timer
sudo k3s kubectl get nodes
sudo k3s kubectl get namespace seatly-prod
sudo k3s kubectl -n kube-system rollout status deployment/traefik --timeout=180s
exit
```

**Expect** `status: done`, both services `active`, one `Ready` node and an `Active` namespace. First boot installs K3s, the secret sync, the daily backup timer, CloudWatch logging and the PROD monitoring exporters. **If it fails** read `sudo tail -n 100 /var/log/seatly-bootstrap.log` in the node shell.

### 6. Connect Jenkins

1. In the IAM console, create one access key for the Seatly CI user. Choose **Application running outside AWS**.
2. In Jenkins (`http://192.168.56.10:8081`), **Manage Jenkins → Credentials**, add:
   - `seatly-aws-ci`, type **Username with password**. Username is the access key ID, password is the secret access key.
   - `seatly-prod-instance`, type **Secret text**, with the value of `$instance` from stage 4.
3. Never save the key in a file. Set the key `Inactive` whenever no release is planned. Rotate it every 90 days.

### 7. Release the application

1. Tag the release commit on `main` with the next free `v1.0.<n>` tag and push the tag. Use a pull request for any code change.
2. In Jenkins open **seatly-dev → Build with Parameters**. Run `PROD_MODE=dry-run` first, then `PROD_MODE=deploy` with `PROD_RELEASE_TAG` set to the tag. Type the release revision at the approval prompt within 30 minutes. Run it on a weekday between 09:00 and 18:00 Dhaka while the node is running.
3. Jenkins runs the DEV gates, copies the five tested image digests to ECR, deploys over SSM and makes one synthetic booking. PROD seeds its own catalogue. No data is copied from DEV.
4. Once PostgreSQL is Ready, open a node shell as in stage 5 and run `sudo seatly-db-monitor seatly-prod` once to create the database monitoring login.

**Expect** a green build and `ci-results/prod/deploy-<revision>.txt` in the build's workspace with matching digests and a passed booking. **If Jenkins is unavailable**, use the manual path in `deploy/kubernetes/overlays/prod/README.md`, "Manual deploy: open the API tunnel". Rollback is in [Roll back a release](#roll-back-a-release).

### 8. Connect monitoring

Prometheus and Grafana run on the DEV VM and reach PROD through the tunnel. With screen sharing off, the owner opens a node shell and reads the scrape token and the cluster CA:

```sh
sudo k3s kubectl -n monitoring get secret prometheus-reader-token -o jsonpath='{.data.token}' | base64 -d
sudo cat /var/lib/rancher/k3s/server/tls/server-ca.crt
```

Save them as `token` and `ca.crt` in the git-ignored `infra/vagrant/.monitoring/prod/` folder on the laptop. Do not paste them anywhere else. Then reload monitoring and open the tunnel:

```powershell
cd infra/vagrant
vagrant provision
cd ../..
```

Continue with [step 4 of the run guide](#4-open-the-monitoring-tunnel). **Expect** `prod-kubernetes`, `prod-traefik` and both `blackbox-prod` probes up. A rebuilt node issues a new token, so repeat this stage after every rebuild.

### 9. Verify the power schedule and backup

Run the stop and start test once, in an agreed window after any export and backup have finished. Use [Start and stop PROD](#start-and-stop-prod), step 2: first with `$action = 'stop'`, then with `$action = 'start'`. Then read the power log:

```powershell
aws logs tail '<power-log-group>' --since 1h --format short
```

**Expect** `action=stop result=stopping` and `action=start result=pending`, then a `Ready` node after the start. The node runs the daily backup at 17:30 Dhaka. Check the first set in the backup bucket under its dated prefix with `SHA256SUMS` uploaded last. See `ops/recovery/README.md`, "Daily backup".

### 10. Add the automatic export (optional)

The daily sales export needs an extra database login, an export image in ECR, a host timer and the reporting workspace. Follow `infra/terraform/prod/README.md`, "Option 2 on PROD", and `ops/node/README.md`, "Option 2 host export (owner install)", in order. Then check the schedule in [option2-auto-export.md](option2-auto-export.md). **Expect** extraction at 16:30 and dispatch at 16:50 Dhaka on weekdays, and a successful `seatly_w1_smoke` run.

When all ten stages pass, follow [Run the project step by step](#run-the-project-step-by-step) for daily operation.

Sources: `infra/terraform/bootstrap/README.md`, `infra/terraform/prod/README.md`, `infra/terraform/prod/bootstrap/node.sh.tftpl`, `deploy/kubernetes/overlays/prod/README.md`, `ops/monitoring/README.md`, "PROD access", `ops/monitoring/kubernetes/base/prometheus-reader.yaml` and `ops/recovery/README.md`.

## Run the project step by step

Use this guide to start, check and show the whole system on a service day, for example for Redmine #660632 on **Monday 28 or Tuesday 29 December 2026**. PROD must already exist; to build it, see [Set up PROD from scratch](#set-up-prod-from-scratch). Work privately through step 8. Share only the recorded material in step 9. Use [step 10](#10-troubleshoot) if a check fails.

### 0. Plan the day

**Redmine and the handover notes · 5 minutes.** Check the slot on #660632 and the shutdown record on #660631. All times below are Dhaka time. Allow extra time for first-time access.

| When | Action |
| --- | --- |
| Before the day | Complete step 1. Arrange for the owner to provide a one-hour token during step 5. |
| About 60 minutes before the session, by 09:00 at the latest | Start DEV. Have the laptop awake and on the approved network for the whole monitoring window. |
| 09:00 | Check the scheduled PROD start and open the tunnel. The probe window starts at 09:10. |
| By 30 minutes before the session | Finish steps 3–8. Check the [checklist](#checklist-before-showing-the-system) and open the recorded material. |
| After the session | Keep monitoring through 17:55. Check export and backup before the 18:00 stop. Finish step 11. |

**Expect** DEV to be halted after the 24 December freeze at 17:00. PROD is stopped until the next service day. The scheduler skips 25 December. The Jenkins release key is `Inactive`. No PROD release is possible. Both Grafana Cloud PROD write tokens are revoked. Use the DEV VM for local monitoring. Make no release or configuration change. Even a dry run makes a booking. The one booking in step 6 is the only checkout.

**If it fails** or the slot leaves too little time after 09:00, agree the check window with the owner on #660632. Do not bypass a holiday or claim an incomplete check passed.

Sources: `docs/09-release-declaration.md`, “Final freeze checklist” and “Sign-off”, `infra/terraform/prod/README.md`, “Week 2 working-day power schedule”, and `ops/monitoring/README.md`, “Alerts”.

### 1. Prepare the laptop

**Once, before the day · allow at least an hour on a fresh Windows laptop.** On the existing operator laptop, keep the prepared checkout and skip cloning.

1. Check [Required local tools](../README.md#required-local-tools). Have PowerShell 7, Git for Windows with Git Bash, VirtualBox, Vagrant, kubectl, Terraform, AWS CLI v2 and the Session Manager plugin available. Allow four CPU threads, 8 GB guest RAM and about 25 GB free disk. Reserve `192.168.56.10` for the VM.
2. Ask the owner for the repository link. In your Git client's clone dialogue, use the approved repository URL and choose a new `Seatly` folder. Open that folder in PowerShell. This is the **repository root**. Check the documentation revision against the handover copy. The freeze tags identify the application release and may predate the handover documents.

```powershell
git rev-parse HEAD
```

**Check access.** Confirm [access](#before-you-start), including local Grafana, Jenkins build history, reporting and Redmine. Ask the owner to confirm the workstation network is approved, the MFA profile works in both shells, the PROD Terraform checkout is initialised and the monitoring CA and scrape access are in place.

**Expect** one commit hash and the handover files `Jenkinsfile` and `docs/09-release-declaration.md`. A clone alone has no halted VM, private monitoring setup or build history. Use the owner's prepared workstation for the checks unless the handover environment is already available on this laptop.

**If it fails** check the repository and access with the owner before proceeding. If the VM is missing, switch to the prepared laptop. Do not provision a replacement, run the local Compose stack or trigger a build.

Sources: `README.md`, “Required local tools” and “Run locally”, `Jenkinsfile`, “Checkout”, [DEV setup](../infra/vagrant/README.md#start-dev), [PROD access](../ops/monitoring/README.md#prod-access) and `infra/terraform/prod/README.md`, “Inputs and review”.

### 2. Start DEV

**PowerShell 7, repository root · 5–10 minutes.** Quit Docker Desktop completely. Keep this window in `infra/vagrant` for shutdown.

```powershell
cd infra/vagrant
vagrant up --provider=virtualbox
vagrant port
kubectl --kubeconfig .kube/seatly-dev.yaml get nodes
kubectl --kubeconfig .kube/seatly-dev.yaml -n seatly-dev get pods
```

**Expect** one `Ready` node. Look for the web, event, booking, relay, payment and ticket workloads plus PostgreSQL and Redis. Expect `Running` with all containers ready. Completed jobs are normal. Keep the kubeconfig private. Open these pages on Windows.

| Page | What to check |
| --- | --- |
| `http://localhost:8180` | Events load. Use the actual host port mapped from guest port 80 if it changed. |
| `http://192.168.56.10:8081` | Sign in to Jenkins. Open `seatly-dev` and find build 70 in the history. |
| `http://192.168.56.10:3000` | Sign in to local Grafana and find the **Seatly** folder. |
| `http://192.168.56.10:9090` | In Prometheus **Targets**, check `dev-kubernetes` and `dev-traefik` are up. PROD can still be down. |

**If it fails** repeat the two kubectl checks after boot. For a VM stall, a different port or a stopped `pdc-agent` see [step 10](#10-troubleshoot). The agent serves the hosted DEV view. Local dashboards work independently.

Sources: `infra/vagrant/README.md`, “Start DEV” and “Jenkins in DEV”, `infra/vagrant/Vagrantfile`, `infra/vagrant/jenkins/smoke.py`, `docs/07-recovery.md`, “Drill conditions and criteria”, and `ops/monitoring/README.md`, “Where it runs”.

### 3. Confirm PROD is running

**Second PowerShell 7 window, repository root · 3–10 minutes from 09:00.** Keep this window at the root through step 5 and for the stop check. With the assigned MFA session active, run the following block. Enter the profile name at the prompt.

```powershell
$env:AWS_PROFILE = (Read-Host 'AWS profile name' -MaskInput).Trim()
$env:AWS_REGION = 'ap-southeast-1'
$instance = terraform -chdir=infra/terraform/prod output -raw instance_id
if ($LASTEXITCODE -ne 0 -or !$instance) { throw 'Lookup failed' }
aws ec2 wait instance-status-ok --instance-ids $instance
if ($LASTEXITCODE -ne 0) { throw 'Instance unavailable' }
```

**Expect** the EC2 status checks to pass and the prompt to return without an error. Keep the instance value private. Have the owner confirm one Ready K3s node. EC2 status alone cannot show that.

**If it fails** check the MFA session and the initialised checkout. For a missed start check the holiday list and `<power-log-group>` in [Start and stop PROD](#start-and-stop-prod). Only in an agreed window, use its manual transition once with `$action = 'start'` and `<power-function>`. Expect `pending` or `running`. Repeat the waiter. Escalate `skipped-holiday` or a failed waiter.

Sources: `infra/terraform/prod/README.md`, “Verify the disk, interface and node” and “Verify stop, start and CloudWatch logs”, `infra/terraform/prod/schedule.tf` and `docs/07-recovery.md`, “Drill conditions and criteria”.

### 4. Open the monitoring tunnel

**Git Bash, repository root · 1–3 minutes.** Open a separate window. Select the same active operator profile as in step 3. Enter its name at the prompt. A profile set in PowerShell does not carry over to an independently opened window.

```sh
read -rp 'Assigned MFA provisioning profile: ' AWS_PROFILE
export AWS_PROFILE
bash ops/monitoring/prod-tunnel.sh
```

**Expect** `PROD tunnel open`. Leave the window open. In Prometheus **Targets**, wait for `prod-kubernetes` and `prod-traefik` to show up. In the Prometheus query box run the following expression.

```promql
probe_success
```

Both `blackbox-prod` entries (home and events) should return `1`. Scrapes run every 30 seconds and probes every minute. The probes can succeed even if the tunnel is down.

**If it fails** read the waiting message. Check DEV, the AWS session in Git Bash and [step 3](#3-confirm-prod-is-running). Allow the script to reconnect. See [Start and check the monitoring tunnel](#start-and-check-the-monitoring-tunnel) and [step 10](#10-troubleshoot) before stopping it. Leave provisioning and access changes to the owner outside the freeze.

Sources: `infra/terraform/prod/README.md`, “Promote the verified DEV images”, `ops/monitoring/prod-tunnel.sh`, `ops/monitoring/README.md`, “What it watches” and “PROD access”, and `docs/06-runbook.md`, “Start and check the monitoring tunnel”.

### 5. Check pods and digests

**PowerShell 7, repository root in the second window · 5–10 minutes.** Keep the tunnel open and screen sharing off. Interactive Session Manager access was refused for the operator profile on 24 December. Port forwarding worked. The monitoring reader cannot list pods. The `seatly-deployer` account can read pods and CronJobs in `seatly-prod` but cannot issue its own token or read nodes.

**A. Prepare the comparison.** Paste this whole block once. It reads [Versions and digests in PROD](09-release-declaration.md#versions-and-digests-in-prod) and defines a check for both environments. A return to the prompt without an error is normal. Stop at the first error in any block.

```powershell
$doc = [IO.File]::ReadAllText((Join-Path $PWD 'docs/09-release-declaration.md'))
if ($doc -notmatch 'v1\.0\.14.{0,100}419c200') { throw 'Unexpected release' }
$table = [regex]::Match($doc, '(?ms)^## Versions and digests in PROD\s*$(.*?)(?=^## |\z)').Groups[1].Value
$map = @{}
foreach ($row in ($table -split '\r?\n')) {
    if ($row -notmatch '^\|[^|]+\|([^|]+)\|[^|]*(sha256:[a-f0-9]{64})') { continue }
    $image = $Matches[1].Trim().Trim([char]96)
    if ($image -like 'grafana/alloy*') { $image = 'alloy' }
    if ($map.ContainsKey($image)) { throw 'Ambiguous digest' }
    $map[$image] = $Matches[2]
}
if ($map.Count -ne 9 -or $table -notmatch 'export image.{0,100}?(sha256:[a-f0-9]{64})') {
    throw 'Missing declaration row'
}
$map['exporter'] = $Matches[1]
$map['booking-relay'] = $map['booking-service']
$map['nginx-exporter'] = $map['nginx-prometheus-exporter']
$map['expire-holds'] = $map['event-service']

function Test-SeatlyPods($namespace, $json) {
    $list = $json | ConvertFrom-Json -AsHashtable
    $apps = 'seatly-web','event-service','booking-service','booking-relay','payment-service','ticket-worker'
    $required = $apps + @('postgres','redis','nginx-exporter')
    if ($namespace -eq 'seatly-prod') { $required += 'alloy' }
    $seen = @{}
    $review = $false
    $running = 0
    $matched = 0
    foreach ($pod in $list.items) {
        if ($pod.metadata.namespace -cne $namespace) { throw 'Unexpected namespace' }
        $phase = $pod.status.phase
        if ($pod.metadata.deletionTimestamp) { $phase = 'Terminating' }
        $name = $pod.metadata.name
        if ($phase -eq 'Succeeded') { "$name COMPLETED JOB (not compared)"; continue }
        $ready = ($pod.status.conditions | Where-Object type -CEQ 'Ready').status
        "$name $phase Ready=$ready"
        if ($phase -ne 'Running' -or $ready -cne 'True') { $review = $true }
        $status = @{}
        foreach ($key in 'containerStatuses','initContainerStatuses','ephemeralContainerStatuses') {
            foreach ($s in $pod.status[$key]) { $status[$s.name] = $s }
        }
        foreach ($key in 'containers','initContainers','ephemeralContainers') {
            foreach ($container in $pod.spec[$key]) {
                $c = $container.name
                $s = $status[$c]
                $digest = 'unavailable'
                if ($s.imageID -cmatch '(?:^|@|://)(sha256:[0-9a-f]{64})$') { $digest = $Matches[1] }
                $result = 'MISMATCH'
                if ($map[$c] -and $digest -ceq $map[$c]) { $result = 'MATCH' }
                "  $c $digest $result"
                if (!$s.ready -or $result -ne 'MATCH') { $review = $true }
                if ($phase -eq 'Running') {
                    $seen[$c] = $true
                    $running++
                    if ($result -eq 'MATCH') { $matched++ }
                }
                if ($namespace -eq 'seatly-prod' -and $c -in $apps -and
                    $pod.metadata.labels.'seatly/revision' -notin '419c200','419c2008c387424815ddbd188cf462086e7681b0') {
                    'PROD revision differs'
                    $review = $true
                }
            }
        }
    }
    foreach ($c in $required) {
        if (!$seen[$c]) { "MISSING running container for $c"; $review = $true }
    }
    "$namespace running containers matched: $matched of $running"
    if ($review) { throw 'Review required' }
}
```

**If it fails** check the root folder, PowerShell version and declaration from step 1 with the owner. Do not edit a digest to make it match.

Sources: `docs/09-release-declaration.md`, “Versions and digests in PROD” and “Final freeze checklist”, `infra/vagrant/jenkins/smoke.py`, `deploy/kubernetes/base/expire-holds.yaml`, `deploy/kubernetes/base/seatly-web.yaml` and `deploy/kubernetes/overlays/prod/alloy.yaml`.

**B. Obtain a one-hour token.** Ask the owner to supply a fresh `seatly-deployer` token through the agreed private channel. Only an authorised issuer with an existing PROD node shell runs the following in `sh` from any directory, with tracing off. Capture the result without displaying it. Use the approved private handover method, then clear the shell variable. Do not run a deployment script.

```sh
set +x
token="$(sudo k3s kubectl -n seatly-prod create token seatly-deployer --duration=1h)"
```

After the handover, the issuer runs this in the same shell.

```sh
unset token
```

**Expect** no token on screen. **If it fails** ask the owner to check issuance. Do not use a scrape token, the Jenkins key or an interactive session under the refused profile.

Sources: `deploy/kubernetes/overlays/prod/README.md`, “Manual deploy: open the API tunnel”, `deploy/kubernetes/scripts/prod-node-run.sh` and `infra/terraform/prod/bootstrap/seatly-deployer.yaml`.

**C. Read PROD.** Back in the same root PowerShell window, paste the block as a unit. Enter the value only at the masked prompt. The temporary client file stays outside the repository. The block clears the token and removes its own temporary file even if a read fails. Never display the file or raw responses.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $ca = [Convert]::ToBase64String([IO.File]::ReadAllBytes(
        (Join-Path $PWD 'infra/vagrant/.monitoring/prod/ca.crt')))
    $file = New-TemporaryFile
    try {
        $token = (Read-Host 'One-hour seatly-deployer token' -MaskInput).Trim()
        if (!$token -or !$ca) { throw 'Missing PROD credentials' }
        $config = @{
            apiVersion = 'v1'
            kind = 'Config'
            clusters = @(@{ name = 'prod'; cluster = @{
                server = 'https://127.0.0.1:16443'
                'certificate-authority-data' = $ca
            } })
            users = @(@{ name = 'operator'; user = @{ token = $token } })
            contexts = @(@{ name = 'prod'; context = @{ cluster = 'prod'; user = 'operator' } })
            'current-context' = 'prod'
        }
        $config | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file.FullName -Encoding utf8
        $pods = kubectl --kubeconfig $file.FullName --request-timeout=30s get pods -n seatly-prod -o json 2>$null
        if ($LASTEXITCODE -ne 0) { throw 'Pod read failed' }
        Test-SeatlyPods 'seatly-prod' $pods
        $job = kubectl --kubeconfig $file.FullName --request-timeout=30s get cronjob scheduled-export -n seatly-prod -o json 2>$null
        if ($LASTEXITCODE -ne 0) { throw 'CronJob read failed' }
        $spec = ($job | ConvertFrom-Json -AsHashtable).spec
        $pin = $spec.jobTemplate.spec.template.spec.containers[0].image
        if ($pin -cnotmatch '@(sha256:[a-f0-9]{64})$' -or $Matches[1] -cne $map['exporter']) {
            throw 'Scheduled export pin differs'
        }
        'scheduled-export MATCH'
    } finally {
        Remove-Variable token,config -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $file.FullName -Force
    }
}
```

**Expect** one line per pod, each running container's digest and `MATCH`, then a separate `scheduled-export MATCH` for the CronJob. The 24 December PROD check at 05:00 UTC matched 10 of 10 including Alloy. A completed job is listed but excluded from the count.

**If it fails** check the tunnel, CA and token in [step 10](#10-troubleshoot). On a mismatch, missing workload, unreadable pin or readiness failure, stop before checkout. Record the failed check and time on #660632 and contact the owner.

Sources: `ops/monitoring/prod-tunnel.sh`, `ops/monitoring/README.md`, “PROD access”, `deploy/kubernetes/scripts/prod-deploy.sh`, `deploy/kubernetes/scripts/prod-apply.sh`, `infra/terraform/prod/bootstrap/seatly-deployer.yaml` and `deploy/kubernetes/components/scheduled-export/scheduled-export.yaml`.

**D. Read DEV independently.** Stay in the same root PowerShell window. Use the DEV file from step 2 with its path relative to the root.

```powershell
$devPods = kubectl --kubeconfig infra/vagrant/.kube/seatly-dev.yaml -n seatly-dev get pods -o json
if ($LASTEXITCODE -ne 0) { throw 'DEV pod read failed' }
Test-SeatlyPods 'seatly-dev' $devPods
```

**Expect** every running container to match. At 05:07 UTC on 24 December DEV matched 9 of 9, without Alloy. The DEV label `242149b` reflected a documentation merge. The eight shared digests matched PROD. The relay uses the booking image. A short-lived job can change the count.

**If it fails** repeat [step 2](#2-start-dev) readiness checks. Stop and escalate any missing entry, `MISMATCH` or unhealthy pod. Never redeploy to make a check pass.

Sources: `infra/vagrant/README.md`, “Start DEV”, `infra/vagrant/jenkins/smoke.py` and `docs/09-release-declaration.md`, “Final freeze checklist”.

### 6. Make one synthetic booking

**Windows browser, approved network · 3–5 minutes.** In the EC2 console in `ap-southeast-1`, find the running instance with the `Project=seatly` and `Environment=prod` tags. Match it privately to step 3. Use its current public IPv4 address for `<node>`. It can change at each start. Keep it out of documents, screenshots and tickets.

1. Open `https://<node>/`. The self-signed certificate warning is expected (PLT-MH7-05). Verify the destination with the owner before accepting a browser exception for this visit. Keep API certificate checks enabled.
2. Choose an event with availability, then **Select seats**. Pick one available seat, enter a synthetic name and email and choose **Hold this seat**. Check the event, seat, amount and **Hold active** on the checkout page.
3. Under **Demo payment**, choose **Approve** and press **Pay** once before the timer expires. Wait for confirmation and the ticket QR code.
4. In the same tab, open **My Tickets → View pass**. Match the confirmed booking, event and seat to the issued ticket. Record the time in Dhaka and UTC, the outcome and any failing step on #660632. Keep the pass and personal details private.

**Expect** one confirmed booking with its own ticket. **If it fails** check the same booking in **My Tickets** before taking any further action. Do not pay again or create another booking. Check [local monitoring](#7-check-local-monitoring), record the failure and escalate to the owner.

Sources: `infra/terraform/prod/README.md`, “Verify the disk, interface and node” and “Working-hours cost”, `docs/09-release-declaration.md`, “Known issues”, and `apps/seatly-web/src/`, `components/events/EventCard.vue`, `components/booking/HoldForm.vue`, `components/booking/MockCardSelector.vue`, `views/CheckoutView.vue`, `views/BookingView.vue` and `views/MyTicketsView.vue`.

### 7. Check local monitoring

**Windows browser · 2–3 minutes.** In `http://192.168.56.10:3000` open **Dashboards → Seatly**. Use a time range covering the booking. Check the latest values.

| View | Healthy result |
| --- | --- |
| **Seatly service health**, select PROD | **Site probe** and **API probe** both succeed. Check **Deployments**, PostgreSQL and Redis are ready. Under **Monitoring**, check **Scrape targets up** and **PROD link**. |
| **Seatly DEV and PROD** | Compare **Ready pods**, **PostgreSQL up** and **Redis up** on both sides. Check restarts are steady and ticket backlog clears. |
| Alertmanager at `http://192.168.56.10:9093` | Check active alerts for both environments. Expect no unresolved alerts. Check the page even outside email hours. |

**Seatly uptime** is a hosted dashboard. Use only a dated capture for historical context. Its running-time figure excludes gaps. For the official result use [Service level](#service-level).

**If it fails** check [tunnel targets and both probes](#4-open-the-monitoring-tunnel). Match the environment and alert name to [Action for each alert](#action-for-each-alert). Record gaps under [Record an instrumentation incident](#record-an-instrumentation-incident). Escalate any fix that would change the frozen system.

Sources: `ops/monitoring/README.md`, “Where it runs”, “What it watches” and “Alerts”, `ops/monitoring/grafana/dashboards/seatly-service-health.json`, `ops/monitoring/grafana/dashboards/seatly-dev-prod.json` and `ops/monitoring/cloud/seatly-uptime-cloud.json`.

### 8. Check the last report

**Databricks reporting workspace, Windows browser · 3–5 minutes.** Open **Jobs → seatly_w1_smoke**. In the run history, open the most recent completed success. Check its finish time, `business_date` and `batch_id`. Check whether a later run failed. In the workspace SQL editor run only this [Gold query](#reporting-re-run-backfill-and-rebuild).

```sql
SELECT sales_date, event_id, event_title, currency, confirmed_count, amount_minor
FROM workspace.seatly.gold_daily_event_sales
ORDER BY sales_date, event_id, currency
```

**Expect** a successful run and one row per sales date, event and currency. Compare counts and amounts with the saved result for the same Dhaka sales dates. Show the run details beside the ordered rows during the private check. The 23 December automatic run succeeded in 59 seconds. An API submission can show as manual.

Extraction is at 16:30 with a five-minute cut-off. Dispatch is at 16:50. The new booking need not appear yet. No eligible changes means no new batch or run. Leave **Run now**, replay and export controls alone.

**If it fails** compare the failure notice and SQL alert with the run history using [Reporting re-run, backfill and rebuild](#reporting-re-run-backfill-and-rebuild), step 4. Record the last success and the discrepancy. Refer recovery to the owner.

Sources: `docs/option2-auto-export.md`, “Schedule and handoff”, “PROD automatic run (23 Dec 2026)” and “Rollback and limits”, and `docs/06-runbook.md`, “Reporting re-run, backfill and rebuild”.

### 9. Show the recorded evidence

**Browser and handover documents · allow 10 minutes to prepare.** Open the [Redmine slide outline](09-release-declaration.md#redmine-slide-outline) and the records below. Check the [checklist](#checklist-before-showing-the-system) before sharing. Show only the slides and reviewed, masked records. Keep live consoles, the booking tab and terminals off screen.

| Slide | What to show in order |
| --- | --- |
| 1. Checkout, recovery and daily sales | Open the [system context](diagrams/01_system_context.svg). Trace a confirmed booking to payment and ticket, then to the daily report. Point to the recorded checkout in build 70. |
| 2. DEV gates and PROD release | In Jenkins **seatly-dev → 70**, use the recorded **Tests**, **Trivy gate** and **DEV smoke and digest trace** results. Show the successful booking and five digests across six workloads. Use the reviewed record `ci-results/prod/deploy-419c200.txt` in the Jenkins workspace on the DEV VM for the approved manual release on 23 December. |
| 3. Rebuild the daily sales report | Show the [data pipeline](diagrams/10_data_pipeline.svg) and the #660623 saved Gold comparisons before and after replay, backfill and rebuild. Show the [23 December automatic run](option2-auto-export.md#prod-automatic-run-23-dec-2026). |
| 4. Missing probes | Show the #660617 report and [service level](09-release-declaration.md#service-level) for 17–18 December. All 1,628 collected probes passed. Against 2,100 scheduled probes this is 77.52%. The 99.00% objective remains unproven. |
| 5. Isolated restore | Open the [21 December result](../ops/recovery/README.md#result-on-21-december-2026) and #660624. Show six checksums, 21 confirmed bookings with matching payments and tickets, zero link errors and a 10-second restore. |
| 6. Drills and rebuild | Show [the three drill results](07-recovery.md#evidence-and-results) on #660625 and [the PROD rebuild](07-recovery.md#rebuild-evidence-and-results) on #660626. No confirmed records were lost. A fresh ticket took 24 min 46 s after rebuild began. |
| 7. Monthly cost | Show the [monthly projection worksheet](08-cost-report.md#4-monthly-projection-worksheet) and cost capture on `CP4_Evidence`. Separate the USD 16.23 projection against USD 19.00 planned from the USD 5.8348 estimate for 1–23 December. |
| 8. Frozen handover | Open [the digest table](09-release-declaration.md#versions-and-digests-in-prod) beside the dated PROD and DEV checks on `CP4_Evidence`. Show 10/10 and 9/9, build 70 and [sign-off](09-release-declaration.md#sign-off). Both `v1.0.14` and `v1.0-final` point to `419c200`. |

**Expect** all eight items to open without starting any work. **If it fails** use the [build 70 record](09-release-declaration.md#v1014-release-prod-application-logs-in-grafana-cloud) and the freeze checklist. Flag missing evidence on #660632. Never run a build, drill, export or release to recreate it.

Sources: `docs/09-release-declaration.md`, “Redmine slide outline”, “Release identity” and “Final freeze checklist”, `Jenkinsfile`, `docs/option2-auto-export.md`, `ops/recovery/README.md`, `docs/07-recovery.md` and `docs/08-cost-report.md`.

### 10. Troubleshoot

**Use the window named in the failed step · allow 2–5 minutes for an initial check.** Return to that step and verify its expected result. Keep any change to access, configuration or workloads outside this walkthrough.

| Symptom | What to do |
| --- | --- |
| VirtualBox stalls or DEV is `NotReady` | Quit Docker Desktop. Check available RAM and disk against [Start DEV](../infra/vagrant/README.md#start-dev). Retry [step 2](#2-start-dev) from `infra/vagrant`. Hyper-V can stay on. |
| DEV events page will not open | Repeat `vagrant port` in `infra/vagrant`. Replace 8180 with the host port opposite guest 80. Jenkins and monitoring use the host-only address. |
| After restart the hosted DEV column is empty or says `socks connect` | Check `pdc-agent` as below. Keep using local Grafana for PROD. |
| A pod stays `Terminating` under `Recreate` | Repeat the pod list. Build 71 stalled on the old DEV relay. The owner removed it before build 72 passed in DEV. See [After build 70](09-release-declaration.md#after-build-70-23-december-2026). Record the pod and escalate. Do not force deletion or rebuild. |
| `SeatlyProdTunnelDown` or no PROD targets | Verify step 3 and the Git Bash login. Allow automatic reconnection. If still down, press Ctrl+C in Git Bash and repeat [step 4](#4-open-the-monitoring-tunnel) once. Check both target groups. Allow two minutes for the alert to clear. Record any gap. |
| No scheduled start | Check the holiday list and power log under [Start and stop PROD](#start-and-stop-prod). Check the latest action, result and EC2 state before an agreed manual start. |
| Pod read fails, token expired or access denied | Confirm the tunnel is open and the owner has checked the current CA. Repeat [step 5 B–C](#5-check-pods-and-digests) with a new one-hour token. Escalate repeated denial. Do not turn off TLS checks. |
| Browser certificate warning | PLT-MH7-05 covers the public web entry only. Recheck the current EC2 address in [step 6](#6-make-one-synthetic-booking). Stop if the address or warning differs from what the owner expects. |

For the optional hosted DEV view only, in the first PowerShell window in `infra/vagrant` inspect the VM containers.

```powershell
vagrant ssh -c "sudo docker ps -a"
```

If the existing `pdc-agent` has stopped and the owner needs that view, start it in the same window. Repeat the list and expect it to be up. Leave its settings unchanged.

```powershell
vagrant ssh -c "sudo docker start pdc-agent"
```

**If it fails** use [Before you start](#before-you-start) to escalate on #660632 with both times, the step and the result. Keep addresses, credentials and raw output private. Use recorded evidence only and state any unresolved issue.

Sources: `infra/vagrant/README.md`, “Start DEV” and “Rebuild and measure”, `docs/06-runbook.md`, “PROD collector (Grafana Cloud)” and “Monitoring loss”, `docs/09-release-declaration.md`, “After build 70” and “Known issues”, `ops/monitoring/prod-tunnel.sh` and `infra/terraform/prod/README.md`, “Verify stop, start and CloudWatch logs”.

### 11. Finish the service day

**After the session · 5–10 minutes at shutdown, excluding the wait for 18:00.** Stop sharing and record the outcome on #660632. Keep the laptop, DEV and tunnel awake for remaining service hours. Hand monitoring to the owner if you must leave.

1. Confirm the 16:30 extraction and 16:50 dispatch outcome with [step 8](#8-check-the-last-report). Check with the owner that writes have finished and the [17:30 backup](#backup-restore-and-node-rebuild) has all seven files, with `SHA256SUMS` last. Escalate unfinished work before the scheduled stop.
2. Let the scheduler stop PROD at 18:00. For an agreed manual stop use [Start and stop PROD](#start-and-stop-prod) with `$action = 'stop'` after the same checks. In the **second PowerShell window at the root**, using the step 3 session, verify the stop.

```powershell
aws ec2 wait instance-stopped --instance-ids $instance
if ($LASTEXITCODE -ne 0) { throw 'Stop unverified' }
```

**Close the tunnel and halt DEV.** Expect a silent return from the waiter. Only after the stop is verified, press Ctrl+C in the **Git Bash tunnel window** and expect `Closing the PROD tunnel.` Wait for any active Jenkins build to finish. In the **first PowerShell window in `infra/vagrant`**, run the following.

```powershell
vagrant halt
vagrant status
```

**Expect** `poweroff`. Record the stop times. **Teardown is separate.** Follow [Clean-up at handover](#clean-up-at-handover) only with the owner's explicit approval and retention scope on #660634.

**If it fails** check the [power log](#start-and-stop-prod) or repeat `vagrant status`. Report an unverified stop to the owner. Keep monitoring if PROD is still serving. Record any [collection gap](#record-an-instrumentation-incident).

Sources: `docs/option2-auto-export.md`, “Schedule and handoff”, `ops/recovery/README.md`, “Daily backup”, `infra/terraform/prod/README.md`, “Verify stop, start and CloudWatch logs”, `ops/monitoring/prod-tunnel.sh` and `docs/06-runbook.md`, “Start and stop DEV”.

## Checklist before showing the system

- [ ] [Steps 0–2](#0-plan-the-day) complete. Slot confirmed on #660632, DEV Ready and build 70 located.
- [ ] [Steps 3–5](#3-confirm-prod-is-running) complete. EC2, node, tunnel, both probes, both digest checks and the export pin verified. Token cleared.
- [ ] [Steps 6–8](#6-make-one-synthetic-booking) complete. One ticket checked and recorded, local alerts reviewed and last successful report identified.
- [ ] [Step 9](#9-show-the-recorded-evidence) ready. Share only the recorded evidence. Keep the release key `Inactive`. Make no release or configuration change.
- [ ] An operator will monitor through the end of service and [verify shutdown](#11-finish-the-service-day).

Sources: `docs/09-release-declaration.md`, “Final freeze checklist” and “Redmine slide outline”.

## Start and stop DEV

1. **Start before monitoring or releasing.** Quit Docker Desktop. From the repository root in Windows PowerShell run:

   ```powershell
   cd infra/vagrant
   vagrant up --provider=virtualbox
   vagrant port
   kubectl --kubeconfig .kube/seatly-dev.yaml get nodes
   ```

2. Wait for `Ready`. Open the mapped HTTP port and Prometheus. Monitoring containers restart with the guest. If setup failed, check free RAM and disk against `infra/vagrant/README.md`, “Start DEV”. Run `vagrant provision` from the same directory and repeat the checks.
3. **Stop after collection ends.** Wait for active Jenkins builds to finish. Stop the tunnel with Ctrl+C. From `infra/vagrant`, run `vagrant halt`. Then run `vagrant status` and check that it shows `poweroff`. If monitoring ended during the service window, record the gap under “Record an instrumentation incident”.

Sources: `infra/vagrant/README.md`, “Start DEV” and “Jenkins in DEV”, and `ops/monitoring/README.md`, “Where it runs”.

## Start and stop PROD

1. **Normal service.** Let the weekday scheduler start the node at 09:00 and stop it at 18:00. It skips the start on 16 and 25 December and still requests the evening stop. Check the 17:30 backup completed and any export finished before shutdown. For a missed start, check the holiday list and power log before intervening.
2. **Manual transition.** Use an agreed window. For a stop, drain traffic and check the backup and export first. In PowerShell at the repository root, use the initialized PROD checkout. Substitute the deployed power function name. Choose one assignment in that shell: `$action = 'start'` for startup or `$action = 'stop'` for shutdown. Then run the block once:

   ```powershell
   $env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
   $env:AWS_REGION = 'ap-southeast-1'
   $instance = terraform -chdir=infra/terraform/prod output -raw instance_id
   $functionName = '<power-function>'
   $testDir = 'infra/terraform/prod/.terraform'
   @{ action = $action } | ConvertTo-Json -Compress | Set-Content -Encoding ascii "$testDir/event.json"
   $meta = aws lambda invoke --function-name $functionName --payload "fileb://$testDir/event.json" --output json "$testDir/result.json" | ConvertFrom-Json
   if ($LASTEXITCODE -ne 0) { throw "Invocation failed for $action." }
   Get-Content "$testDir/result.json"
   if ($meta.FunctionError) { throw "Lambda returned a function error for $action." }
   ```

3. **Check a start.** Expect `pending` or `running`. A holiday returns `skipped-holiday`. On a service day run `aws ec2 wait instance-status-ok --instance-ids $instance`. To continue the daily run, open [the tunnel](#4-open-the-monitoring-tunnel) and [pod checks](#5-check-pods-and-digests). Only as an alternative for an authorised operator, run `aws ssm start-session --target $instance`, then `sudo k3s kubectl get nodes` in that shell. Require one Ready node and check both browse probes after opening the tunnel.
4. **Check a stop.** Expect `stopping` or `stopped`. Run `aws ec2 wait instance-stopped --instance-ids $instance`. If either transition fails, run `aws logs tail <power-log-group> --since 1h --format short` with the private log group name. Check the action, result and EC2 state before retrying. Escalate a failed waiter or a missed backup.

Sources: `infra/terraform/prod/schedule.tf`, `holidays` and `aws_cloudwatch_event_rule.power`, and `infra/terraform/prod/README.md`, “Verify stop, start and CloudWatch logs” and “Verify the disk, interface and node”.

## Start and check the monitoring tunnel

1. Keep DEV and the workstation awake for the service day. With PROD running and your AWS session active, run `bash ops/monitoring/prod-tunnel.sh` from the repository root in Git Bash. Leave the terminal open. The script refreshes the browse address and reconnects after a drop.
2. In Prometheus, open **Targets**. Check that `prod-kubernetes` and `prod-traefik` are up. Query `probe_success` and check that both PROD entries return 1. A green browse probe alone cannot verify the tunnel.
3. If targets stay down, check the power state and AWS session, then restart the tunnel. After node replacement, refresh the scrape token and CA as described in `ops/monitoring/README.md`, “PROD access”. Run `vagrant provision` in `infra/vagrant` and check Targets again.

Sources: `ops/monitoring/prod-tunnel.sh` and `ops/monitoring/README.md`, “PROD access” and “What it watches”.

## PROD collector (Grafana Cloud)

1. **Set up on the node.** Before release or after a rebuild, check the ServiceAccount, three metrics bindings and separate log Role and RoleBinding against `ops/monitoring/kubernetes/overlays/prod/alloy-reader.yaml`. The PROD monitoring overlay includes them. Reconcile missing or changed objects by applying the reviewed manifest.

   Check for Secret `seatly-grafana-cloud` in `seatly-prod`. Create it if missing. Enter `GRAFANA_CLOUD_REMOTE_WRITE_URL`, `GRAFANA_CLOUD_USERNAME` and `GRAFANA_CLOUD_WRITE_TOKEN` at hidden prompts and pass the values to kubectl through standard input. Keep the token out of the command line, shell history and chat. Terraform and the secrets sync do not restore this Secret. Without it the Alloy pod cannot start and the release fails while waiting for rollout.

   Add `GRAFANA_CLOUD_LOKI_URL`, `GRAFANA_CLOUD_LOKI_USERNAME` and `GRAFANA_CLOUD_LOKI_WRITE_TOKEN` to the same Secret before release. Use the complete push endpoint. Enter the values at hidden prompts and pass them to kubectl through standard input. Keep the metrics keys. Alloy cannot start without all six keys.

   Create the Loki token from an access policy with only the `logs:write` scope for the stack used by Seatly. Without that scope, Alloy logs `final error sending batch` with status 401 and `loki_write_sent_entries_total` stays at 0. After changing any key, run `sudo k3s kubectl -n seatly-prod rollout restart deploy/seatly-alloy` because Alloy reads the Secret only at startup.

2. **Check after release.** Run `sudo k3s kubectl -n seatly-prod get deployment seatly-alloy`. Expect `1/1` ready. In Grafana Cloud Explore, `up{env="prod"}` returns the `prod-kubernetes` and `prod-traefik` targets. `probe_success{job="blackbox-prod-internal"}` returns two series.

   Use an approved booking journey to produce non-health traffic. Select Loki in Explore. Check `{env="prod"}` for each of the six services that emitted eligible JSON in the selected window. Health, readiness and metrics requests are filtered out. Check that no line contains an email address, IP address or token.

3. **Stop without a release.** Run these commands on the node.

   ```sh
   sudo k3s kubectl -n seatly-prod scale deployment/seatly-alloy --replicas=0
   sudo k3s kubectl -n seatly-prod get deployment seatly-alloy
   ```

   The next release restores one replica. An older rollback slot without Alloy leaves it running. Scale it to zero if needed.

4. **On 24 December 2026**, revoke both PROD write tokens (metrics and logs) in Grafana Cloud. Verify both revocations in the access policies and check that fresh PROD samples and logs stop. Use local Grafana, the monitoring tunnel and Alertmanager for live checks. Keep the Alloy scan review separate. Its exceptions are due on 31 January 2027.

**DEV data source.** The private data source connection (PDC) has its own credential. On a fresh VM, provision the agent from the stack's PDC setup with that credential kept private. Check the connection status and query DEV Prometheus through the hosted data source. If the DEV column is empty and you see `socks connect` errors, check `pdc-agent` with `sudo docker ps -a` in the DEV VM. If it stopped, run `sudo docker start pdc-agent` and check that its restart policy is `unless-stopped`.

## Deploy a release

1. **Automatic release (#660612).** Put exactly one matching `v1.0.<n>` tag on the main merge commit. Use the next free number. For a local merge, push both refs with `git push --atomic origin main <tag>`. A tag push alone starts no build. Follow the `seatly-dev` build with `PROD_MODE=off`. Tests, Trivy, DEV rollout, synthetic checkout and digest checks must pass. Passing the DEV gates is the client's standing approval. The decision runs Monday to Friday from 09:10 up to but excluding 14:30 Dhaka. No matching tag ends at DEV. Multiple matches fail the decision.
2. **Manual release.** For a late tag or missed window, open **seatly-dev → Build with Parameters** in working hours. Select `PROD_MODE=dry-run` to rehearse, or `deploy` to release. Set `PROD_RELEASE_TAG` to the numeric release tag on the build commit (optional for dry-run). Check the release record and type its revision within 30 minutes. A dry run copies real images, checks the overlay on PROD and makes one booking on the live release.
3. **Verify.** Jenkins checks the copied digests and runs `bash deploy/kubernetes/scripts/prod-deploy-ssm.sh`. For a deploy, open the build's `ci-results/prod/deploy-<revision>.txt`. Match the running image IDs across six application Deployments to the five promoted digests. Require Ready workloads and a successful booking. For the approved manual release on 23 December see [build 70](09-release-declaration.md#v1014-release-prod-application-logs-in-grafana-cloud).
4. **On failure.** Open the first failed stage. Correct a failed gate or tag mismatch before another build. For an apply or smoke failure, check rollback below before any retry. The planned freeze is Thursday 24 December at 17:00 Dhaka. The final tag `v1.0-final` does not match the numeric rule and starts no release.

Sources: `deploy/kubernetes/overlays/prod/README.md`, “Automatic release after DEV” and “Manual Jenkins fallback”, `Jenkinsfile`, “PROD release decision” through “PROD deploy over SSM”, and `docs/04-technical-specification.md`, “Build, promote and observe”.

## Roll back a release

1. **Failed deploy.** Let the node reapply its saved last good release and repeat the smoke booking. The build stays failed even when service returns. Check the SSM result for the restored revision, compare running digests and confirm home and events are healthy. Keep the failed build and probe output.
2. **Fault found after a successful release.** In **seatly-dev → Build with Parameters**, select `PROD_MODE=rollback-dry-run` and leave `PROD_RELEASE_TAG` empty. Within 30 minutes type the previous revision saved on the node. Match it to the prior successful release record. This checks the saved overlay and makes a booking on the live release.
3. When the rehearsal passes, repeat with `PROD_MODE=rollback`, the tag empty and the same typed revision. Jenkins runs `bash deploy/kubernetes/scripts/prod-deploy-ssm.sh` in rollback mode. Require the previous tag and revision in the result, matching runtime digests, a passing booking and healthy probes.
4. If there is no saved release, the revision differs or the fallback fails, stop release attempts. Preserve `ci-results/prod/` and escalate with the serving revision and probe results. If the node is lost, use “Backup, restore and node rebuild”.

Sources: `Jenkinsfile`, “PROD rollback preflight” through “PROD manual rollback over SSM”, and `deploy/kubernetes/scripts/prod-deploy-ssm.sh`, manual and automatic rollback results.

## Backup, restore and node rebuild

1. **Backup.** Before a manual stop or node replacement, stop new writes and let payments and ticket work finish. On PROD run `sudo systemctl start seatly-backup.service` for a fresh set. For a manual or scheduled backup, run `sudo journalctl -u seatly-backup.service -n 20 --no-pager`. Require the completion message for seven files uploaded and the final `SHA256SUMS` in the dated set. An incomplete set cannot be used. Keep the last verified set, resolve the upload error and repeat with writes quiet.
2. **Restore.** On an isolated host, prepare a private restore root and reader as in [ops/recovery/README.md, “Isolated restore”](../ops/recovery/README.md#isolated-restore). Use the S3 prefix of the dated backup set for `<backup-prefix>`. From the repository root run:

   ```sh
   bash ops/recovery/restore.sh --s3 '<backup-prefix>' --target drill-download --target-isolated --verify-only
   bash ops/recovery/restore.sh --local "$SEATLY_RESTORE_ROOT/drill-download/set" --target drill-load --target-isolated
   ```

   Proceed to the load only if all six checksums pass. Require manifest totals, latest confirmation and all nine link checks to agree. Keep the failed target and original set if they differ. Retry under fresh target names.
3. **Replace a lost node.** Follow [docs/07-recovery.md, “Single-node replacement”](07-recovery.md#single-node-replacement). For a planned replacement, obtain approval, verify the backup and save the release files and baseline off-node first. Use the documented one-node replacement and follow-up plan. Run `seatly-prod-redeploy` with the saved tag and source build. Restore with writers paused. Compare records, restore traffic only after a fresh booking has a ticket, and verify the tunnel. On a mismatch, keep writes paused and follow “Stop and fallback”.

| Recovery evidence on 21 December | Result |
| --- | --- |
| Isolated restore (#660624) | PROD backup finished 05:53:06 UTC. All 6 checksums matched. The restore took 10 s. It recovered 21 confirmed bookings, 21 payments and 21 tickets for SGD 51600 minor units. All 9 linked-record checks found 0 problems. Backup age was 3 h 05 min and the latest confirmation was 5 h 31 min old against the 9 h target. |
| Failure drills (#660625) | Pod kill about 6 s, database restart about 13 s, node reboot about 89 s (upper bound). Data loss was 0 in each drill. No confirmed record was missing, extra or changed. The automatic certificate check after boot (NFR-AVL-03) is unverified. |
| Full rebuild (#660626) | DEV records matched after 55 s. A new booking had a ticket after 85 s. The one-off redeploy job passed its dry run against PROD. On 22 December the full PROD rebuild passed: a fresh booking had its ticket after 24 min 46 s, browse recovered after 14 min 0 s and data loss was 0. |

Sources: `ops/recovery/README.md`, “Daily backup” and “Result on 21 December 2026”, and `docs/07-recovery.md`, “Evidence and results” and “Rebuild evidence and results”.

## Secret rotation

1. Rotate the Jenkins CI key every 90 days. Create a second key in IAM and update the Jenkins username/password credential `seatly-aws-ci`. Enter both parts directly in Jenkins.
2. Run the manual release `dry-run` above. Check promotion, SSM and the live smoke booking. On success deactivate and delete the old key. Deactivate the active key when no release is planned.
3. If verification fails, keep the old key available and correct the Jenkins credential before retrying. For a suspected exposure, deactivate the affected key and escalate immediately. Its SSM access runs as root.
4. For PROD application secret rotation, update the private inputs and increment `secrets_version`. Terraform writes 12 SecureStrings (11 application values and one Databricks token). Review the plan before apply. Follow “Verify the state and exporter” for the write-only state check. The node syncs only the 11 application values at boot. The host exporter reads the token separately. Coordinate the consumer restart and check readiness and checkout. Stop if the check fails.

Sources: `docs/adr/0002-jenkins-ci-user.md`, “Consequences”, `infra/terraform/prod/README.md`, “Jenkins CI user (#660605)” and “Inputs and review”, and `docs/04-technical-specification.md`, “Deviations and known gaps”.

## Service level

**Requirements:** NFR-AVL-01, PLT-MH5-05, NFR-OBS-02 and AS-08.

### Definition

| Item | Value |
| --- | --- |
| SLI | Successful one-minute Blackbox browse probes ÷ scheduled probes in the service window |
| Entries | Home (`/`) and events (`/api/events`), probed separately |
| Probes | Prometheus job `blackbox-prod` for PROD and `blackbox-dev` for DEV, every 60 s, from the DEV VM |
| Service window | Monday to Friday, 09:10–17:55 Asia/Dhaka (03:10–11:55 UTC), not on 16 or 25 December |
| Scheduled probes | 525 per entry per service day, 1050 per environment per service day |
| SLO | 99 % of scheduled probes successful over the reporting period (NFR-AVL-01, AS-04) |
| Missing samples | Counted as failures, unless each gap is recorded as an instrumentation incident (AS-08) |

The window is the same as the PROD alert hours (`prod-working-hours` and `prod-holidays` in `ops/monitoring/alertmanager/alertmanager.yml`). PROD runs Monday to Friday from 09:00 to 18:00 Asia/Dhaka (`infra/terraform/prod/schedule.tf`), so the window starts 10 minutes after the start and ends 5 minutes before the stop. The SRS proposed Sunday to Thursday, 09:00–18:00 (AS-04). The PROD schedule and the alert hours use Monday to Friday, so the SLI follows them.

The PROD probes go to the public HTTPS entry point. They do not use the monitoring tunnel, so a lost tunnel does not lower the SLI. They stop when the DEV VM stops.

### Measure it

`ops/monitoring/sli-report.sh` reads the probe results from Prometheus on the DEV VM. Prometheus keeps 15 days of data, so run the report within 15 days. Run it only after the last day's window has closed (17:55 Asia/Dhaka). Run it from `infra/vagrant` on the workstation:

```
vagrant ssh -c "bash /seatly/ops/monitoring/sli-report.sh prod 2026-12-17"
vagrant ssh -c "bash /seatly/ops/monitoring/sli-report.sh prod 2026-12-17..2026-12-18 /seatly/report.txt"
```

- The first argument is `prod` or `dev`. The second is one day or a range `FIRST..LAST` of at most 15 days.
- Weekends, 16 December and 25 December are listed as not service days and are not counted.
- The optional third argument saves a copy of the report. The script never overwrites an existing file.
- `PROMETHEUS_URL` changes the Prometheus address (default `http://127.0.0.1:9090`).

The report shows:

- the period, the window and the SLO.
- for each day and entry: scheduled, collected, missing, successful and failed probes.
- the numerator (successful probes), the denominator (scheduled probes) and the missing samples.
- the SLI with missing samples counted as failures, and the SLI with gaps treated as incidents, each marked `met` or `missed`.
- each gap in collection, the failed probes and the alerts that fired in the window.

To check a day by hand, get the window close of that day as a Unix time in the VM, for example `date -u -d '2026-12-17 11:55' +%s` (1797508500). Then run these in Prometheus (`http://192.168.56.10:9090`):

```
count_over_time(probe_success{job="blackbox-prod"}[525m] @ 1797508500)
sum_over_time(probe_success{job="blackbox-prod"}[525m] @ 1797508500)
```

The first gives the collected probes and the second the successful probes for each entry. They must match the report.

### Record an instrumentation incident

Record one when the report lists a gap, or when the DEV VM, the workstation or its approved public IP was not available during the window (AS-08). Do not edit or delete Prometheus data.

1. Note the date, the start and end times (Asia/Dhaka), the entries affected and the missing probes from the report.
2. Write the cause and what was done.
3. Add it as a note on the Redmine ticket for that day, with the report attached.
4. In the SLI result, state which figure is claimed. Use "gaps as incidents" only if every listed gap is recorded. Otherwise use "missing counted as failures".

### Monitoring loss

| Loss | What happens | What to do |
| --- | --- | --- |
| Tunnel (`prod-tunnel.sh` closed or broken) | After 3 minutes `SeatlyProdTunnelDown` fires and is emailed during the PROD alert hours. It holds back the single PROD `SeatlyTargetDown` and `SeatlyUnavailable` alerts. PROD Kubernetes metrics stop. Blackbox probes continue. | Check the tunnel window in Git Bash. Restart it with `bash ops/monitoring/prod-tunnel.sh`. If it is running, check that the PROD node is up and that the scrape token was copied again after a rebuild. The resolved email confirms recovery. |
| Collector (DEV VM or a monitoring container down) | No probes, no scrapes and no Alertmanager email. Only the CloudWatch alarms still send email. | Start the VM with `vagrant up` in `infra/vagrant`. The containers restart by themselves. Record the gap as an instrumentation incident. |
| Grafana Cloud collector (seatly-alloy stopped, Secret missing or token expired) | No PROD data reaches Grafana Cloud; after 3 minutes SeatlyProdTelemetryDown fires there. The DEV stack, tunnel and outside probe are not affected. | Follow `SeatlyProdTelemetryDown` below. After the planned cut-off use the local monitoring path. |

To test the tunnel alert (NFR-OBS-02), during the PROD alert hours: close `prod-tunnel.sh` with Ctrl+C and note the time. Wait for the `SeatlyProdTunnelDown` firing email. Start the tunnel again and note the time. Wait for the resolved email. Check in Prometheus that `blackbox-prod` probes continued during the test.

### Alert hours

- PROD alerts are emailed Monday to Friday, 09:10–17:55 Asia/Dhaka, and never on 16 or 25 December.
- DEV alerts are never muted.
- The CloudWatch alarms on the PROD instance (CPU utilisation, CPU surplus credits and system status) email at any time, independently of the DEV VM.

### Evidence

The SLI reports and the live tunnel-loss test are on Redmine #660617. The alert tests are on #660616.

On 17–18 December, 09:10–17:55 Dhaka, all 1,628 collected PROD probes succeeded. With missing probes counted as failures, availability was 1,628 of 2,100 scheduled probes, or **77.52%**. The 99.00% objective is not proven.

## Action for each alert

Use the environment, service and instance labels from the alert. Run PromQL in DEV Prometheus unless the rule is hosted. For host commands use the affected guest, or Session Manager for PROD. For the EC2 waiter, set `$instance` as in “Start and stop PROD”.

| Alert | What it means | First check | Fix | Escalate when |
| --- | --- | --- | --- | --- |
| SeatlyUnavailable | Home or events failed for 3 min. | Run `probe_success == 0` in Prometheus. Open the failed entry. | Restore the affected ingress or workload. For a bad release follow rollback. Check both entries. | The entry stays down or checkout fails. |
| SeatlyTargetDown | One scrape target has been down for 3 min. | Run `up{job!~"blackbox-.*"} == 0`. Read the error in Targets. | Restore the named exporter or repair scrape access. For all PROD targets down, check the tunnel first. | The target stays down after access and workload health are restored. |
| SeatlyProdTelemetryDown (hosted) | No healthy PROD scrape targets for 3 min. Check the external probes separately for service failure. | Check node health, Alloy readiness (1/1), outbound HTTPS, the metrics write scope and remote write errors in Alloy logs. | Before the cut-off, correct the connection or credentials and restart Alloy after a credential change. In hosted Explore confirm all expected `prod-kubernetes` and `prod-traefik` targets are up and check for the resolved email. | Escalate persistent loss or a missing resolution to the engineering lead. After planned revocation use local monitoring. |
| SeatlyProdTunnelDown | No PROD scrape target answers for 3 min. | Run PromQL `up{env="prod", job=~"prod-kubernetes\|prod-traefik"}`. Check for all zeros or no series. | Follow “Start and check the monitoring tunnel”. Allow 2 min for the alert to clear after recovery. | The node is healthy but targets stay down after reconnect and credential checks. |
| SeatlyPodCrashLoop | CrashLoopBackOff in the last 5 min or more than 3 restarts in 15 min. | Run `max_over_time(kube_pod_container_status_waiting_reason{reason="CrashLoopBackOff"}[5m])` in Prometheus. Check the named pod's restarts and previous container log. | Correct the startup error or roll back the release that introduced it. | Restarts continue or the service has no Ready pod. |
| SeatlyHighMemory (node-memory) | Node memory available below 10% for 5 min. | Run `free -m` on the node. Check available memory and recent load. | Pause optional load and check that available memory recovers. | Pressure persists or workloads lose readiness. |
| SeatlyHighMemory (oomkilled) | A container was killed for exceeding available memory in the last 15 min. | Run `kube_pod_container_status_last_terminated_reason{reason="OOMKilled"}` in Prometheus. Match the container and termination time. | Reduce its load. Roll back a release that raised usage. Check readiness before resuming. | Kills recur or a data service cannot recover. |
| CloudWatch CPU high (`cpu_high`) | Average CPU at least 80% for two 5 min periods. | Run `uptime` on PROD. Compare load with the CPUUtilization graph and active jobs. | Pause optional traffic or jobs. Watch CPU and browse probes. | CPU stays high after load falls or probes fail. |
| CloudWatch surplus credits (`cpu_credits`) | EC2 charged surplus CPU credits in a 5 min period. | Run `uptime` on PROD. Check CPUSurplusCreditsCharged and the power log for excess run time. | End optional load. Restore the scheduled stop after backup. | New charges continue or projected spend exceeds plan. |
| CloudWatch system status (`status_recover`) | AWS system status failed for 2 min. | Run `aws ec2 wait instance-status-ok --instance-ids $instance`. Check EC2 recovery history. | Let EC2 recover the node. Then check Ready, stores, tunnel and both browse entries. **Never force this alarm. Its recover action restarts the node.** | The waiter fails, health stays down or records differ. |
| Seatly daily report failed | The job notice and SQL email identify a failed report run. | Run the Gold `SELECT` in “Reporting re-run, backfill and rebuild”, step 5. Compare to the last good result. Match the email day, step and reason to the run history. | Correct the input or failed check. Replay the accepted batch and compare totals. | Gold changed on failure, totals still differ or either email is missing. |

Sources: `ops/monitoring/prometheus/rules/seatly.yml`, group `seatly`, `infra/terraform/prod/alerts.tf`, metric alarms `cpu_high`, `cpu_credits` and `status_recover`, and `data/databricks/databricks.yml`, alert `seatly_report_failure`. Node checks come from `infra/vagrant/scripts/measure-dr1.sh`.

## Reporting re-run, backfill and rebuild

**Requirements:** PLT-MH8-05, PLT-MH8-07 and PLT-MH8-08.

1. **Re-run one date.** Save the current Gold result from step 5. In Jobs, open `seatly_w1_smoke` and choose **Run now with different parameters**. Use the original `business_date` (YYYY-MM-DD) and `batch_id` from the successful `workspace.seatly.report_runs` row. Together they select the retained CSV and manifest under `volume_root/date=YYYY-MM-DD/`. Let the job supply a new run ID. Repeat with the same inputs after the first run succeeds. Each replay replaces the affected sales dates. The new run changes `run_id` and `published_at`. Compare `event_title` and the columns in step 5 with the baseline. All six business columns and the totals must match.
2. **Backfill a past date.** Select the past export's business date and batch UUID and run the same job. If the day has several batches, run each accepted batch in its original export order. Check the affected Dhaka sales dates and confirm unrelated dates still match the baseline. The export folder uses the business date. Gold groups bookings by the Dhaka date of confirmation, which can differ.
3. **Rebuild Silver and Gold.** For a clean rebuild use an isolated reporting workspace with empty or absent `workspace.seatly.silver_bookings` and `workspace.seatly.gold_daily_event_sales`. Make the retained CSV/manifest pairs available at the private Volume path there. For the same-workspace rebuild used in the drill, first rename the Silver and Gold tables with a date suffix. Never drop them. Use the original successful run history to list each distinct accepted batch needed for the comparison range, including earlier bookings and later updates affecting those dates. Run each pair as in step 1 in original export order, waiting for success between batches. The job creates the tables and rebuilds them from those files. In the same workspace, compare both rebuilt tables with their renamed originals. Keep the originals until the comparison passes, or restore them if it fails.
4. **Check a failure and recover.** Supply the deployment recipient through `BUNDLE_VAR_failure_recipient`. For the fault drill use a separate test batch for a day with a good report. Keep the CSV and its hash intact and change a per-currency amount in the test manifest's `confirmed_amounts_by_currency`. Keep `confirmed_amount_minor` unchanged so the Week 1 batch verification passes and the reporting check fails. Check that the job fails and two emails arrive. The job sends a short failure notice. The SQL alert email, **Seatly daily report failed**, contains `day=YYYY-MM-DD step=check:totals_match reason=...` with the differing totals. For a `verify_batch` failure the line has `step=verify_batch`. Match it to `business_date`, `failed_step` and `reason` in the failed run's history row. Compare Gold with the saved good result. Correct the test input and re-run the accepted batch for that day.
5. **Compare totals and link evidence.** Run the query below before the drill and after each run. Save the ordered rows for the same sales dates each time. Each date, event and currency must have one row. Compare both count and amount for every key, including missing or extra keys. Link the baseline, failed run, received email, replay runs, backfill and clean rebuild comparisons on #660623.

   ```sql
   SELECT sales_date, event_id, event_title, currency, confirmed_count, amount_minor
   FROM workspace.seatly.gold_daily_event_sales
   ORDER BY sales_date, event_id, currency
   ```

Runs for 9, 18 and 21 December are retained. On 21 December the failed check and both emails, same-day rerun, backfill and same-workspace rebuild all passed (#660623).

## Clean-up at handover

After the last service day · #660634. **Teardown requires the owner's explicit approval at that time.** Stop before removing anything if approval or retention scope is unclear.

- [ ] Record approval and scope on #660634. End bookings and drain writes. Finish the export and backup. Verify the last set and preserve required data, release records and recorded evidence outside the resources being removed.
- [ ] End release and reporting activity. Disable power schedules through the reviewed configuration. Close the tunnel and stop DEV after evidence collection. Verify that the Jenkins release access key remains `Inactive` after the 24 December cut-off. Deactivate the alert publisher key when its duties end.
- [ ] Review removal of bucket deletion protection. Empty approved application image stores and all approved raw and backup object versions and delete markers. Destroy the PROD Terraform root first. Keep the remote state backend until the PROD operation finishes.
- [ ] Migrate the bootstrap state to protected local storage and verify it. Only then empty state bucket versions and delete markers. Destroy the bootstrap root last.
- [ ] Check for leftover compute, volumes, snapshots, bucket versions and delete markers, images, logs, alarms, schedules and parameters. Attach the dated inventory to #660634. Record each retained item and its reason. Investigate unexpected leftovers before closure.

Sources: `infra/terraform/prod/README.md`, “Handover clean-up”, and `docs/08-cost-report.md`, “Resource inventory” and “Inventory reconciliation”.

| Handover check | Position at the freeze (#660628, #660631) |
| --- | --- |
| Cost | The first Week 4 check on 21 December showed USD 4.1333 billed for 1–21 December against USD 14.32 planned for the engagement. At the second check on 24 December 2026 at 10:38 Dhaka (04:38 UTC), Cost Explorer showed USD 5.8348 for 1–23 December 2026. All 23 days were still estimated. The standard month projection remains USD 16.23 with the USD 5.00 allowance against USD 19.00 planned. |
| Security | The source and five images had 0 secret scan findings. The public certificate is self-signed (PLT-MH7-05). The pipeline has no secret scan (PLT-MH7-06). Private Volume grants were not rechecked. The backup bucket has no expiry rule. Automatic export is part of `v1.0.12`. It was applied to PROD and tested on 22 Dec 2026. The weekday schedule runs from 23 Dec. |

Source: `docs/08-cost-report.md`, “Monthly projection worksheet”, “Cost Explorer check” and “Security checks”.
