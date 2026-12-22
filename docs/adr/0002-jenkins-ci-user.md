# 0002 — Jenkins CI user with an access key

**Version 1.0 · 21 December 2026**

**Status:** Accepted. Decided 10 December 2026 (#660605), recorded 14 December 2026.

## Context

Jenkins runs on the DEV VM, outside AWS, and has to copy release images to ECR and start the PROD deploy. The existing pipeline role, `trainee-30248-seatly-role-pipeline`, requires MFA, so an unattended Jenkins build cannot assume it.

## Decision

Create the IAM user `trainee-30248-seatly-user-ci` with one access key, stored only in the Jenkins credential `seatly-aws-ci`. Terraform creates the user and its policy. The key is created by hand, so it never enters Terraform state or Git.

The policy allows three things:

- Push and describe images in the five Seatly ECR repositories.
- Send the `AWS-RunShellScript` document to the Seatly instance only.
- Read the command result, the caller identity and the instance description.

The user also carries the trainee permissions boundary.

## Alternatives considered

- **Pipeline role with MFA:** it uses short-lived credentials, but a person must enter a code for each session. It remains the operator fallback for image promotion.
- **OIDC federation:** it needs no stored key, but AWS must reach the issuer over public HTTPS. This Jenkins has only a private address.
- **IAM Roles Anywhere:** it issues short-lived credentials from a certificate, but it needs a certificate authority that the project does not have yet.

## Consequences

Jenkins can release to PROD without a person handling AWS credentials. The cost is a long-lived key that must be protected and rotated.

**Main risk:** `AWS-RunShellScript` runs as root on the node. Anyone holding the key can run any command on PROD, including reading its secrets and data. Jenkins releases automatically only when a commit with a `v1.0.<n>` tag passes the DEV gates. That check and the namespace-scoped deploy token limit the pipeline, not the key. Treat the key as root access to the node.

Controls:

- The policy names one instance and one document.
- CloudTrail records each `SendCommand` call.
- The key is rotated every 90 days and deactivated when no release is planned.

Review this decision when the project has a certificate authority. A custom SSM document that runs only the deploy script would also reduce the risk. It is not implemented.
