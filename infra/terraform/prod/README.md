# Production infrastructure

**Purpose:** Provision Seatly’s AWS resources in ap-southeast-1 for its single-node production environment.

**Owns:** Production resource definitions and their Terraform state.

**Talks to:** The S3 state backend and the AWS services that host and support PROD.

**Tech:** Terraform >= 1.11 with AWS provider 6.25.x.

**Status:** Week 2, Phase 2. The production node, registry and image publishing role are defined alongside the Phase 1 resources.

**Requirements:** PLT-MH1-02, PLT-MH2-02, PLT-MH2-03, AWS-02 through AWS-05.

## Week 2

The commands and plan counts in this section describe the Phase 1 revision. For a deployed Phase 1 environment, use [Week 2 production node](#week-2-production-node).

Phase 1 adds the VPC, internet gateway, one public subnet in `ap-southeast-1a`, its route table and association, and the application security group. Each approved client network gets one HTTPS ingress rule. Egress permits HTTPS and HTTP for Ubuntu apt mirrors. The node role and instance profile support Session Manager, image pulls from the five Seatly repositories, production parameter reads and writes to the seven-day application log group. The exporter keeps its MFA trust and its orders-prefix and token permissions under the new name `trainee-30248-seatly-role-export`.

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

In the ignored `secrets.tfvars`, fill all ten application values with fresh PROD credentials. Generate each password, API token or HMAC key separately with `openssl rand -hex 32` in a private terminal with logging off. For each Laravel app key use `openssl rand -base64 32` and prepend `base64:`. Set `databricks_token` to the existing workspace PAT from the operator's secure copy. Restrict access to this file. The eleven Standard SecureStrings use the default SSM key and write-only values. To rotate them, update the values and increment `secrets_version`. This writes all eleven supplied values.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned MFA-authenticated provisioning profile'
terraform -chdir=infra/terraform/prod init -backend=false -lockfile=readonly
terraform -chdir=infra/terraform/prod validate
terraform -chdir=infra/terraform/prod init -reconfigure -lockfile=readonly
terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.prod-plan'
if ($LASTEXITCODE -ne 0) { throw 'Planning failed.' }
```

Review the saved plan against the Week 1 state. For one distinct client CIDR expect `27 to add, 0 to change, 2 to destroy`. Each additional distinct CIDR adds one ingress rule. The two replacements are `aws_iam_role.export` and `aws_iam_role_policy.export`. All four resources under `module.raw` must show no changes. Stop if any other resource changes or is destroyed.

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
Run `terraform -chdir=infra/terraform/prod plan '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' '-out=terraform.tfstate.prod-plan'` and confirm only your HTTPS ingress rule changes.
Apply the reviewed plan with `terraform -chdir=infra/terraform/prod apply '-var-file=terraform.tfvars' '-var-file=secrets.tfvars' terraform.tfstate.prod-plan`. Never edit the security group by hand in the console.

Phase 2 adds the instance. For backup access without an inbound rule, run `aws ssm start-session --target <instance_id> --document-name AWS-StartPortForwardingSession --parameters portNumber=443,localPortNumber=8443` with its instance ID, then open `https://localhost:8443` while the session is running.

### Verify the state and exporter

Check the rendered state and raw backend state in memory. The checks print only a count. Each SecureString must have a null `value`, no stored write-only or insecure value, and `has_value_wo` set to true.

```powershell
function Test-ParameterState($parameters) {
    if ($parameters.Count -ne 11) { throw 'Expected eleven SSM parameters.' }
    foreach ($p in $parameters) {
        if ($p.type -ne 'SecureString' -or $p.has_value_wo -ne $true -or
            $null -ne $p.value -or $null -ne $p.value_wo -or $p.insecure_value) {
            throw 'A parameter failed the write-only state check.'
        }
    }
    Write-Output '11 SecureStrings passed the write-only state check.'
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

Expect **14 to add, 0 to change, 0 to destroy**. Check for one launch template, one EC2 instance, five ECR repositories, five lifecycle policies, one pipeline role and its inline policy. The Ubuntu AMI lookup is a data read. The primary ENI and root volume belong to the instance launch. Stop if the plan includes any other changes, including changes to the raw bucket, export role or SSM parameters. On AccessDenied, check the Owner tag, prefix, instance type, storage and role boundary. Report the exact AWS error if it persists.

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

### Working-hours cost

Stop the single node after the working day and before weekends and holidays. Start it for the next working window. The operator handles this until the Phase 3 schedule is deployed. EC2 compute charges stop while the instance is stopped. The root volume and stored ECR images continue to incur storage charges. Each repository keeps the ten newest images for rollback. The public IPv4 address changes across a stop/start. Use the instance ID for SSM and repeat the readiness checks after the next start.

The template pins the K3s release used by DEV. Rebuilding the instance picks up edits to user data. Moving to a newer Ubuntu AMI also requires a deliberate template update because Terraform ignores subsequent AMI lookup changes. The root disk is deleted on termination.
