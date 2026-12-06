# Terraform state bootstrap

**Purpose:** Create the encrypted, versioned S3 backend used to store and lock infrastructure state.

**Owns:** Definition of the remote state bucket.

**Talks to:** Amazon S3 and the production Terraform root that uses the backend.

**Tech:** Terraform >= 1.10, AWS provider 6.25.x and Amazon S3.

**Status:** Week 1 smoke path.

**Requirements:** PLT-MH2-02.

Run from the repository root in PowerShell using the assigned trainee AWS profile. Ask for approval before applying a plan. The first initialization is local and creates the bucket with AES-256 encryption, versioning and all public access blocks.

```powershell
$env:AWS_PROFILE = Read-Host 'Assigned trainee AWS profile'
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap validate
terraform -chdir=infra/terraform/bootstrap plan -out=terraform.tfstate.bootstrap-plan
# After plan approval
terraform -chdir=infra/terraform/bootstrap apply terraform.tfstate.bootstrap-plan
```

After the bucket configuration succeeds, allow S3 versioning to propagate before migrating any state. Confirm the migration prompt.

```powershell
Copy-Item infra/terraform/bootstrap/backend.tf.example infra/terraform/bootstrap/backend.tf
terraform -chdir=infra/terraform/bootstrap init -migrate-state
```

For a new checkout after migration, copy the backend template before the first `terraform init`. It uses `bootstrap/terraform.tfstate` and the native S3 lockfile. Keep the provisioning profile available for backend operations, including deletion of the lockfile. Both the generated backend file and saved plan are Git-ignored. Continue with the [production data prerequisites](../prod/).
