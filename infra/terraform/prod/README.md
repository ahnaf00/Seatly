# Production infrastructure

**Purpose:** Provision Seatly’s AWS resources in ap-southeast-1 for its single-node production environment.

**Owns:** Production resource definitions and their Terraform state.

**Talks to:** The S3 state backend and the AWS services that host and support PROD.

**Tech:** Terraform >= 1.11 with AWS provider 6.25.x.

**Status:** Week 2, Phase 3. The production node has a holiday-aware working-day power schedule.

**Requirements:** PLT-MH1-02, PLT-MH2-02, PLT-MH2-03, AWS-02 through AWS-05.

## Week 2

The staged plan totals below are historical. For a fresh setup check the current inputs and six ECR repositories, each with a lifecycle policy. For a deployed Phase 1 environment, use [Week 2 production node](#week-2-production-node).

Phase 1 adds the VPC, internet gateway, one public subnet in `ap-southeast-1a`, its route table and association, and the application security group. The security group holds its rules inline. They allow HTTPS ingress from each approved client network, outbound HTTPS and outbound HTTP for Ubuntu apt mirrors. The trainee isolation policy denies creating tagged security-group rules, so the rules are part of the security group, which carries all five tags. The node role and instance profile support Session Manager, image pulls from the five Seatly repositories, production parameter reads and writes to the seven-day application log group. The exporter keeps its MFA trust and its orders-prefix and token permissions under the new name `trainee-30248-seatly-role-export`.

### Inputs and review

Complete the [state bootstrap](../bootstrap/) first. Run the commands in PowerShell from the repository root. On first setup, copy both templates. Keep existing input files when returning to this checkout.

```powershell
if (!(Test-Path infra/terraform/prod/terraform.tfvars)) {
    Copy-Item infra/terraform/prod/terraform.tfvars.example infra/terraform/prod/terraform.tfvars
}
if (!(Test-Path infra/terraform/prod/secrets.tfvars)) {
    Copy-Item infra/terraform/prod/secrets.tfvars.example infra/terraform/prod/secrets.tfvars
}
```

In `terraform.tfvars`, set the assigned trainee IAM user ARN and replace the sample client address with the approved IPv4 CIDRs. Keep the region at `ap-southeast-1` and start `secrets_version` at 1.

In the ignored `secrets.tfvars`, fill all 11 application values with fresh PROD credentials. Generate each password, API token or HMAC key separately with `openssl rand -hex 32` in a private terminal with logging off. For each Laravel app key use `openssl rand -base64 32` and prepend `base64:`. Set `databricks_token` to the existing workspace PAT from the operator's secure copy. Restrict access to this file. The 12 Standard SecureStrings (11 application values and one Databricks token) use the default SSM key and write-only values. To rotate them, update the values and increment `secrets_version`. This writes all 12 supplied values.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA-authenticated provisioning profile'
terraform -chdir=infra/terraform/prod init -backend=false -lockfile=readonly
terraform -chdir=infra/terraform/prod validate
terraform -chdir=infra/terraform/prod init -reconfigure -lockfile=readonly
terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.prod-plan'
if ($LASTEXITCODE -ne 0) { throw 'Planning failed.' }
```

The historical Phase 1 plan against the Week 1 state for one distinct client CIDR showed `24 to add, 0 to change, 2 to destroy`. Additional client CIDRs extend the security group's ingress rule and do not add resources. The two replacements are `aws_iam_role.export` and `aws_iam_role_policy.export`. All four resources under `module.raw` must show no changes. Stop if any other resource changes or is destroyed.

### One-time token migration and apply

Schedule a short pause between exports. Confirm the current PAT is securely available in `secrets.tfvars` and that the approved plan shows `aws_ssm_parameter.databricks_token` as a new resource. Only for the first migration of the existing hand-made parameter, run the deletion below immediately before applying. If the parameter is already managed by Terraform, skip this deletion, including on retries. Importing the parameter would persist its decrypted value in versioned state. AWS requires a 30-second wait before reusing its name. [SSM DeleteParameter](https://docs.aws.amazon.com/systems-manager/latest/APIReference/API_DeleteParameter.html)

```powershell
aws ssm delete-parameter --name /trainee-30248/seatly/databricks-token --region ap-southeast-1
if ($LASTEXITCODE -ne 0) { throw 'Token deletion failed. Check the AWS error before continuing.' }
Start-Sleep -Seconds 30
```

Apply the reviewed plan with both input files. Terraform needs the ephemeral inputs again because it omits their values from the plan. On AccessDenied, check the Owner tag, name prefix and role boundary, then report the exact AWS error if it persists.

```powershell
terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.prod-plan
if ($LASTEXITCODE -ne 0) { throw 'Apply failed. Review the error and current state before retrying.' }
```

### If your public IP changes

Run `curl https://checkip.amazonaws.com` and replace your old entry in `allowed_ingress_cidrs` in `terraform.tfvars` with the new IPv4 address followed by `/32`.
Run `terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.prod-plan'` and confirm only `aws_security_group.app` changes, in place.
Apply the reviewed plan with `terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.prod-plan`. Never edit the security group by hand in the console.

Phase 2 adds the instance. For backup access without an inbound rule, run `aws ssm start-session --target <instance_id> --document-name AWS-StartPortForwardingSession --parameters portNumber=443,localPortNumber=8443` with its instance ID, then open `https://localhost:8443` while the session is running.

### Verify the state and exporter

Check the rendered state and raw backend state in memory. The checks print only a count. Each SecureString must have an empty or null `value`, no stored write-only or insecure value, and `has_value_wo` set to true. AWS provider 6.x records an empty string for write-only parameters.

```powershell
$expectedCount = 12  # PROD after the Option 2 apply on 22 Dec 2026.
function Test-ParameterState($parameters) {
    if ($parameters.Count -ne $expectedCount) { throw "Expected $expectedCount SSM parameters." }
    foreach ($p in $parameters) {
        if ($p.type -ne 'SecureString' -or $p.has_value_wo -ne $true -or
            -not [string]::IsNullOrEmpty($p.value) -or $null -ne $p.value_wo -or -not [string]::IsNullOrEmpty($p.insecure_value)) {
            throw 'A parameter failed the write-only state check.'
        }
    }
    Write-Output "$expectedCount SecureStrings passed the write-only state check."
}
$shown = terraform -chdir=infra/terraform/prod show -json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Could not render the state.' }
Test-ParameterState @($shown.values.root_module.resources | Where-Object type -eq aws_ssm_parameter | ForEach-Object { $_.values })
$state = terraform -chdir=infra/terraform/prod state pull | Out-String | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Could not read the backend state.' }
Test-ParameterState @($state.resources | Where-Object type -eq aws_ssm_parameter | ForEach-Object { $_.instances } | ForEach-Object { $_.attributes })
Remove-Variable shown,state
```

Configure a separate named AWS profile that assumes the export role using MFA. The source profile and MFA serial should belong to the same trainee IAM user.

```powershell
$traineeProfile = $env:AWS_PROFILE
$roleArn = terraform -chdir=infra/terraform/prod output -raw export_role_arn
$mfaSerial = Read-Host 'Assigned MFA device ARN'
aws configure set role_arn $roleArn --profile seatly-export
aws configure set source_profile $traineeProfile --profile seatly-export
aws configure set mfa_serial $mfaSerial --profile seatly-export
aws configure set region ap-southeast-1 --profile seatly-export
aws sts get-caller-identity --profile seatly-export --region ap-southeast-1 --query Arn --output text
```

Run the denied-action test below with this profile. The expected response is `AccessDenied` for the write outside `orders/`. Keep the actual response for #659613. An authentication failure before the S3 request does not establish the denial.

```powershell
$probe = New-TemporaryFile
try {
    aws s3api put-object --profile seatly-export --region ap-southeast-1 --bucket trainee-30248-seatly-s3-data-raw --key "outside-orders/denied-$([guid]::NewGuid()).txt" --body $probe.FullName --if-none-match '*'
    if ($LASTEXITCODE -eq 0) { throw 'The exporter unexpectedly wrote outside orders/.' }
} finally {
    Remove-Item -LiteralPath $probe.FullName
}
```

Confirm the ARN contains `assumed-role/trainee-30248-seatly-role-export/`. With the [export and smoke run prerequisites](../../../data/export/) in place, use a fresh synthetic booking older than five minutes and the approved workspace. The script checks the assumed role, S3 and Volume checksums, and downstream row and amount totals. A new evidence file under `data/out/evidence/` records success for this run.

```powershell
$workspace = Read-Host 'Databricks workspace HTTPS origin'
$python = (Resolve-Path data/export/.venv/Scripts/python.exe).Path
.\data\export\run-w1-smoke.ps1 -AwsProfile seatly-export -DatabricksProfile seatly-smoke -DatabricksHost $workspace -Python $python
```

## Week 2 production node

### Review and apply

Start from the repository root in PowerShell with the Phase 1 resources already applied, the same two local input files, and the assigned MFA provisioning profile. Phase 2 adds no inputs. Keep the existing secrets version and values.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
$env:AWS_REGION = 'ap-southeast-1'
terraform -chdir=infra/terraform/prod init -reconfigure -lockfile=readonly
if ($LASTEXITCODE -ne 0) { throw 'Backend initialization failed.' }
terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.phase2-plan'
if ($LASTEXITCODE -ne 0) { throw 'Planning failed.' }
terraform -chdir=infra/terraform/prod show terraform.tfstate.phase2-plan
```

The historical Phase 2 plan showed **14 to add, 0 to change, 0 to destroy**. The current configuration defines six ECR repositories (five applications and the exporter) and six lifecycle policies. Check the launch template, EC2 instance, pipeline role and inline policy too. The Ubuntu AMI lookup is a data read. The primary ENI and root volume belong to the instance launch. Stop if the plan includes any other changes, including changes to the raw bucket, export role or SSM parameters. On AccessDenied, check the Owner tag, prefix, instance type, storage and role boundary. Report the exact AWS error if it persists.

After reviewing and approving that saved plan, run:

```powershell
terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.phase2-plan
if ($LASTEXITCODE -ne 0) { throw 'Apply failed. Review the error and state before retrying.' }
$instance = terraform -chdir=infra/terraform/prod output -raw instance_id
terraform -chdir=infra/terraform/prod output -raw pipeline_role_arn
terraform -chdir=infra/terraform/prod output ecr_repository_urls
```

### Verify the disk, interface and node

Use the same PowerShell session. The single disk should be gp3, 30 GiB and encrypted. Check the disk and primary ENI for `Owner=trainee-30248`, `Project=seatly`, `Environment=prod` and `CostCenter=bjit-academy-ysd6-devops-cloud-final-project`. Their respective Name tags are `trainee-30248-seatly-ebs-app-01` and `trainee-30248-seatly-eni-app-01`.

```powershell
aws ec2 wait instance-status-ok --instance-ids $instance
aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$instance" --query 'Volumes[].{Id:VolumeId,Type:VolumeType,GiB:Size,Encrypted:Encrypted,Tags:Tags}' --output json
aws ec2 describe-network-interfaces --filters "Name=attachment.instance-id,Values=$instance" --query 'NetworkInterfaces[].{Id:NetworkInterfaceId,Device:Attachment.DeviceIndex,Tags:TagSet}' --output json
aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$instance" --query 'InstanceInformationList[].PingStatus' --output text
```

Once SSM reports `Online`, open a shell using the AWS CLI and the Session Manager plugin.

```powershell
aws ssm start-session --target $instance
```

Inside that shell, wait for first boot to finish. Expect an enabled, active service, one Ready node at the DEV version, an Active `seatly-prod` namespace and a ready Traefik deployment listening on host port 443.

```bash
sudo cloud-init status --wait
sudo systemctl is-enabled k3s
sudo systemctl is-active k3s
sudo k3s kubectl get nodes
sudo k3s kubectl get namespace seatly-prod
sudo k3s kubectl -n kube-system rollout status deployment/traefik --timeout=180s
sudo k3s kubectl -n kube-system get deployment traefik -o jsonpath='{range .spec.template.spec.containers[*].ports[*]}{.name}{" "}{.hostPort}{"\n"}{end}'
exit
```

For first-boot errors, read `sudo tail -n 100 /var/log/seatly-bootstrap.log` in the session. The node uses its instance profile to pull private ECR images. Phase 2 creates the namespace for a later application release.

### Promote the verified DEV images

Run from Bash on the linux/amd64 DEV VM after the DEV release passes. The script needs the generated release file, AWS CLI, Python 3 with PyYAML (Ubuntu package `python3-yaml`), curl, tar, sha256sum and jq. Use the assigned trainee user's source profile on that VM. Configure the MFA role profile once using the `pipeline_role_arn` output above.

```bash
read -rp 'Pipeline role ARN from Terraform: ' role_arn
read -rp 'Assigned trainee source profile on DEV: ' source_profile
read -rp 'Assigned MFA device ARN: ' mfa_serial
aws configure set role_arn "$role_arn" --profile seatly-pipeline
aws configure set source_profile "$source_profile" --profile seatly-pipeline
aws configure set mfa_serial "$mfa_serial" --profile seatly-pipeline
aws configure set region ap-southeast-1 --profile seatly-pipeline

cd /seatly
record="$HOME/seatly-promotion-$(date -u +%Y%m%dT%H%M%SZ).json"
AWS_PROFILE=seatly-pipeline bash deploy/kubernetes/scripts/promote-to-ecr.sh "$record" &&
  jq -e 'length == 5 and all(.[]; .dev_digest == .ecr_digest)' "$record"
```

The script copies each Seatly image by its DEV manifest digest and names the immutable ECR tag `sha256-<hex>`. It queries ECR by that tag and publishes the JSON record only after all five digests match. Keep the record with the DEV release evidence. A partial run can be retried against the same release.

### Jenkins CI user (#660605)

The IAM user `trainee-30248-seatly-user-ci` uses the trainee permissions boundary. It can push images to the five Seatly ECR repositories. It can send `AWS-RunShellScript` only to the Seatly instance and read the result. `SendCommand` runs as root on the node. Treat the CI key like node root access.

The historical CI user plan showed **2 to add, 0 to change, 0 to destroy**. Apply only if the plan adds the user and its inline policy and shows no other changes.

1. After apply, create one access key for the user in the IAM console. Choose **Application running outside AWS**.
2. Store the key only in Jenkins as the `seatly-aws-ci` username/password credential. Use the access key ID as the username and the secret access key as the password. Never save the key in a file.
3. Run `terraform -chdir=infra/terraform/prod output -raw instance_id`. Store the output in Jenkins as the `seatly-prod-instance` secret text credential.

Rotate the key every 90 days. Create the second key, update `seatly-aws-ci` and run a Jenkins dry-run build. Once it passes, deactivate and delete the old key. Deactivate the active key when no release is planned.

### Working-hours cost

Stop the single node after the working day and before weekends and holidays. Start it for the next working window. The operator handles this until the Phase 3 schedule is deployed. EC2 compute charges stop while the instance is stopped. The root volume and stored ECR images continue to incur storage charges. Each repository keeps the ten newest images for rollback. The public IPv4 address changes across a stop/start. Use the instance ID for SSM and repeat the readiness checks after the next start.

The template pins the K3s release used by DEV. Rebuilding the instance picks up edits to user data. Moving to a newer Ubuntu AMI also requires a deliberate template update because Terraform ignores subsequent AMI lookup changes. The root disk is deleted on termination.

## Week 2 working-day power schedule

Two enabled EventBridge rules invoke `trainee-30248-seatly-lambda-power` Monday through Friday. The defaults are 09:00 and 18:00 Dhaka time, or 03:00 and 12:00 UTC. The Lambda skips a start on a listed Dhaka holiday and always requests a stop on the evening rule, even on holidays. The preceding working day's stop covers the night before a holiday. The `v1.0.12` export timer dispatches at 16:50 Dhaka on weekdays from 23 Dec 2026. Check export and the 17:30 backup before the 18:00 stop.

To change the window, set `start_hour_dhaka` and `stop_hour_dhaka` in the local `terraform.tfvars`. Use whole hours from 6 through 23 with the stop later than the start. Earlier hours fall on the previous UTC weekday. Set `holidays` to the full list of Dhaka dates to skip, in `YYYY-MM-DD` format. The defaults are `["2026-12-16", "2026-12-25"]`. To pause both rules, set `state = "DISABLED"` in the shared `aws_cloudwatch_event_rule.power` block in `schedule.tf`. Set it back to `"ENABLED"` to resume. Review and apply each change through Terraform.

### Review and apply the schedule

Run from the repository root in PowerShell, using the existing production input files and an MFA-authenticated provisioning profile. The historical Phase 3 plan after Phase 2 showed **10 to add, 0 to change, 0 to destroy**. Review the role, inline policy, log group, Lambda, two rules, two targets and two invoke permissions. The archive data source packages the handler locally. Keep the same working directory and its `.terraform/power.zip` through apply.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA provisioning profile'
$env:AWS_REGION = 'ap-southeast-1'
terraform -chdir=infra/terraform/prod init -reconfigure -lockfile=readonly
if ($LASTEXITCODE -ne 0) { throw 'Backend initialization failed.' }
terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.phase3-plan'
if ($LASTEXITCODE -ne 0) { throw 'Planning failed.' }
terraform -chdir=infra/terraform/prod show terraform.tfstate.phase3-plan
```

After approving the saved plan, run this command in the same session.

```powershell
terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.phase3-plan
if ($LASTEXITCODE -ne 0) { throw 'Apply failed. Review the AWS error and state.' }
```

### Verify stop, start and CloudWatch logs

Use an agreed interruption window on a working day outside the scheduled transitions and after exports and backups finish. Allow time for the node to restart. The stop and start tests use the deployed instance. A holiday start returns `skipped-holiday`, so choose an unlisted date for the full restart test.

```powershell
$instance = terraform -chdir=infra/terraform/prod output -raw instance_id
if ($LASTEXITCODE -ne 0) { throw 'Could not read the instance ID.' }
$functionName = 'trainee-30248-seatly-lambda-power'
$testDir = 'infra/terraform/prod/.terraform'
foreach ($action in 'stop', 'start') {
    @{ action = $action } | ConvertTo-Json -Compress | Set-Content -Encoding ascii "$testDir/event.json"
    $meta = aws lambda invoke --function-name $functionName --payload "fileb://$testDir/event.json" --output json "$testDir/result.json" | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw "Invocation failed for $action." }
    Get-Content "$testDir/result.json"
    if ($meta.FunctionError) { throw "Lambda returned a function error for $action." }
    if ($action -eq 'stop') {
        aws ec2 wait instance-stopped --instance-ids $instance
    } else {
        aws ec2 wait instance-status-ok --instance-ids $instance
    }
    if ($LASTEXITCODE -ne 0) { throw "EC2 waiter failed after $action." }
}
aws logs tail /trainee-30248/seatly/prod/power --since 1h --format short
```

Look for `action=stop result=stopping` (or `stopped`) and `action=start result=pending` (or `running`). Repeat the log query if delivery is still in progress, then use the production node's SSM and K3s checks above to confirm it returned to Ready.

### Handover clean-up

The guideline requires destroying everything at handover. Preserve the required evidence outside AWS first. Both the raw bucket and the state bucket use `prevent_destroy`. Removing that protection requires an explicit, reviewed code change. Empty the ECR repositories and all versions and delete markers in the raw bucket before destroying the production root.

Run `terraform -chdir=infra/terraform/prod destroy '-var-file=terraform.tfvars' '-var-file=secrets.tfvars'` first and review the proposed deletions at the confirmation prompt. Keep the state backend available through that operation. Then migrate the bootstrap state to a protected local backend with `terraform init -migrate-state` in the bootstrap root after removing its S3 backend configuration. Verify the local bootstrap state before emptying all versions and delete markers from the state bucket. Run `terraform -chdir=infra/terraform/bootstrap destroy` last. Check the final inventory for retained disks, snapshots, images, bucket versions and logs.

## Option 2 on PROD

The 22 Dec 2026 Option 2 apply added 3 resources and changed 3. PROD now expects 12 SecureStrings (11 application values and the workspace token).

The following procedure was run on PROD on 22 Dec. The host used pinned PyPI packages. The staged overlay remains suspended on disk. After any re-apply, patch the live CronJob back to `suspend=false` to resume extraction.

1. Add the privately generated `EXPORT_DB_PASSWORD` for `export_ro` to the existing private `app_secrets` input. Preserve the ten existing values, the workspace token and `secrets_version`. Each key owns a separate SSM SecureString.
2. Review a PROD Terraform plan using the normal private inputs. Expect one parameter, one repository and its lifecycle policy, node pull and AssumeRole access, an additional export trust statement, an entry in `ecr_repository_urls`, and a new default launch-template version. Stop for an instance change, parameter rotation, replacement, or unrelated drift.
3. Apply the reviewed plan with the same private inputs. The current instance keeps its bootstrap files. A future rebuild stages the exporter with its timer disabled.
4. From the approved source, build the Linux amd64 image with `data/export` as context. Using an authorized publisher, push an immutable revision tag to the `export` entry of `ecr_repository_urls` and verify the registry digest. In a private release copy of `deploy/kubernetes/overlays/prod-export/kustomization.yaml`, set a Kustomize `images` entry with `name: scheduled-export`, the output URL as `newName`, and the verified `digest`. Add a `configMapGenerator` named `seatly-export` with literal `SOURCE_GIT_COMMIT` set to the full image source commit. Render and verify the digest, ConfigMap reference, PROD namespace and suspension.
5. In an owner Session Manager shell, stage the same source with Linux line endings. Install `infra/terraform/prod/bootstrap/seatly-secrets-sync.sh` as root, mode 0700, at `/usr/local/sbin/seatly-secrets-sync` and restart `seatly-secrets-sync.service`. Verify the new `seatly-export` Secret exists without displaying its contents. After booking migrations, provision or verify the restricted `export_ro` login with that password, booking database CONNECT, schema USAGE, SELECT on bookings, and SELECT/INSERT/UPDATE on export_watermarks. Confirm host and pod connectivity. Run `sudo bash ops/node/install-export.sh install`, prepare its venv from the approved wheelhouse, fill the private mode-0600 host environment (including the same password and export role), and create the spool owned by 10001:10001, mode 0700, per the [host instructions](../../../ops/node/README.md#option-2-host-export-owner-install). Apply only the prepared optional overlay.
6. With the timer disabled and CronJob suspended, create a one-off Job from `cronjob/scheduled-export` in `seatly-prod` and wait for completion. For an approved eligible booking, check the dated journal, start `seatly-export.service`, and verify service success, journal state `run_started`, the committed watermark, and the corresponding successful reporting run. An empty extraction cannot verify dispatch. After verification, unsuspend the CronJob in the optional release and enable `seatly-export.timer`. Check the next weekday extraction at 16:30 and dispatch at 16:50 Dhaka.

**Rollback.** Suspend the CronJob and run `sudo bash ops/node/install-export.sh disable`. Let active work finish and preserve the spool, journal and watermark for retry. Remove only the optional release's CronJob, two NetworkPolicies and revision ConfigMap. To retire the infrastructure, restore the prior sync script before removing the new parameter, review removal of the node trust/access and new resources, and arrange retention or authorized removal of images before retiring the non-empty repository. Remove only the export Secret and retire the dedicated database login when unused. Keep the existing application parameters and token version.
