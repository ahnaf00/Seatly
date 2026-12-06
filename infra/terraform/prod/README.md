# Production infrastructure

**Purpose:** Provision Seatly’s AWS resources in ap-southeast-1 for its single-node production environment.

**Owns:** Production resource definitions and their Terraform state.

**Talks to:** The S3 state backend and the AWS services that host and support PROD.

**Tech:** Terraform >= 1.10 with AWS provider 6.25.x.

**Status:** Week 1 smoke path. The Week 2 infrastructure extends this root.

**Requirements:** PLT-MH1-02, PLT-MH2-02, PLT-MH2-03, AWS-02 through AWS-05.

Complete the [state bootstrap](../bootstrap/) first. Using the same provisioning profile, copy the example and enter the assigned IAM user's ARN in the ignored `terraform.tfvars`. Review the plan before applying it.

```powershell
Copy-Item infra/terraform/prod/terraform.tfvars.example infra/terraform/prod/terraform.tfvars
notepad infra/terraform/prod/terraform.tfvars
terraform -chdir=infra/terraform/prod init
terraform -chdir=infra/terraform/prod validate
terraform -chdir=infra/terraform/prod plan -out=terraform.tfstate.prod-plan
# After plan approval
terraform -chdir=infra/terraform/prod apply terraform.tfstate.prod-plan
```

In AWS Systems Manager Parameter Store in `ap-southeast-1`, manually create the Standard SecureString `/trainee-30248/seatly/databricks-token` using the default `alias/aws/ssm` key and the workspace PAT. Enter the value directly in the console. Set `Name` to the full parameter path, `Owner` to `trainee-30248`, `Project` to `seatly`, `Environment` to `prod` and `CostCenter` to `bjit-academy-ysd6-devops-cloud-final-project`. Share the existence of the parameter when it is ready.

Configure a separate named AWS profile that assumes the export role using MFA. The source profile and MFA serial should belong to the same trainee IAM user.

```powershell
$traineeProfile = $env:AWS_PROFILE
$roleArn = terraform -chdir=infra/terraform/prod output -raw export_role_arn
$mfaSerial = Read-Host 'Assigned MFA device ARN'
aws configure set role_arn $roleArn --profile seatly-export
aws configure set source_profile $traineeProfile --profile seatly-export
aws configure set mfa_serial $mfaSerial --profile seatly-export
aws configure set region ap-southeast-1 --profile seatly-export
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

Continue with the [export and smoke run](../../../data/export/).
