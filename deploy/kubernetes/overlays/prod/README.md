# PROD overlay

**Purpose:** Run the released Seatly workloads on the single PROD EC2 K3s node.

**Owns:** PROD runtime configuration, the PROD seed Job and the generated release component.

**Talks to:** The PROD K3s API through SSM Run Command (Jenkins) or an SSM port-forward (operator), ECR for application images and SSM Parameter Store through the node bootstrap.

**Tech:** K3s v1.37.3+k3s1 with secrets encryption, Kustomize.

**Status:** Implemented - D8-01 (#660605), D8-02 (#660606)

**Requirements:** C-06, PLT-MH1-02, PLT-MH1-03, PLT-MH2-04, PLT-MH4-02, PLT-MH7-01, DR-DATA-05.

This Kustomize overlay deploys the shared Seatly workloads to the
`seatly-prod` namespace on the production K3s node.

Node bootstrap creates the Namespace, the `seatly-deployer` ServiceAccount
and its RBAC bindings. The bootstrap service `seatly-secrets-sync.service`
loads SSM SecureStrings into Kubernetes Secrets. The overlay therefore
contains no Secret or Namespace manifests.

Released `v1.0-final` / `v1.0.11` uses manual booking export. The separate `prod-export` overlay was applied to PROD from the local branch on 22 Dec 2026. A patch unsuspended its CronJob, which is now active. The separate overlay is not yet in a released tag and remains excluded from this overlay. See the [owner release steps](../../../../docs/option2-auto-export.md#future-release).

## Release

### Automatic release after DEV

Merge into `main` and push a single `v1.0.<n>` tag on the merge commit straight away. Use the next free number. If you merge locally, tag the merge commit and push both refs together with `git push --atomic origin main <tag>`.

The `seatly-dev` job polls `main`, runs all DEV gates and checks the remote tags after the DEV smoke test. Passing the DEV gates is the client's standing approval. From 09:10 up to but excluding 14:30 Dhaka time, Monday to Friday, the polled build promotes the tagged commit without a prompt. Jenkins copies the five tested image digests to ECR, verifies them, deploys to PROD and runs the PROD smoke test.

Jenkins archives the promotion record and smoke log under `ci-results/prod`. A deploy also archives the deploy record there. Record the commit, image digests and gate results on the Redmine release page.

### Manual Jenkins fallback

Use **Build with Parameters** if the tag arrived after the release decision, the build passed DEV outside the window, or you need a dry-run. A tag push alone does not start a build. Start the fallback during working hours while the PROD node is running.

1. For a dry-run, choose `PROD_MODE=dry-run`. The tag is optional. Type the release revision at the approval prompt. Jenkins copies images to ECR for real using immutable tags, runs server-side dry runs on PROD and makes one synthetic booking on the live release.
2. To deploy, choose `PROD_MODE=deploy` and set `PROD_RELEASE_TAG` to the tag on the commit being built. After DEV passes, type the release revision at the approval prompt. A manual build with `PROD_MODE=off` ends after DEV.

### Jenkins credentials

Set up two Jenkins credentials once. See [Jenkins CI user](../../../../infra/terraform/prod/README.md#jenkins-ci-user-660605).

- `seatly-aws-ci` (Username with password). Use the CI user's access key ID as the username and its secret access key as the password.
- `seatly-prod-instance` (Secret text). Use the Terraform `instance_id` output.

### Manual deploy: open the API tunnel

Use this operator path when Jenkins is unavailable. On the DEV VM, run `deploy/kubernetes/scripts/promote-to-ecr.sh` with the Seatly pipeline role assumed. In the same shell, pass its promotion record to the PROD release script.

```bash
bash deploy/kubernetes/scripts/prod-release.sh /path/to/promotion.json
```

The script verifies the five DEV application digests against the promotion record and ECR, then writes the git-ignored `release/` component. PROD pulls those same image digests from ECR (PLT-MH4-02). Push the release tag on the recorded commit.

From the workstation, forward local port 16443 to the K3s API through Session Manager. Port 6443 stays closed at the security group.

```bash
aws ssm start-session --target <instance-id> --document-name AWS-StartPortForwardingSession --parameters 'portNumber=6443,localPortNumber=16443'
```

In a Session Manager shell on the node, print the cluster CA and a one-hour deploy token. Copy them into the deploy shell only; never save them to a file in the repository.

```bash
sudo base64 -w0 /var/lib/rancher/k3s/server/tls/server-ca.crt
sudo k3s kubectl -n seatly-prod create token seatly-deployer --duration=1h
```

### Deploy

In Git Bash on the workstation, with the tunnel open:

```bash
export SEATLY_PROD_CA_B64='<cluster CA from the node>'
export SEATLY_PROD_TOKEN='<deploy token from the node>'
export SEATLY_RELEASE_TAG=v1.0.0
export SEATLY_CONFIRM_REVISION='<revision printed by prod-release.sh>'
bash deploy/kubernetes/scripts/prod-deploy.sh
```

The script refuses to run if the tag does not point at the release revision or the deployer lacks a needed permission. It writes its record to `ci-results/prod/deploy-<revision>.txt`.

### Smoke test

```bash
python3 deploy/kubernetes/scripts/prod-smoke.py https://<public-host> --evidence ci-results/prod
```

A pass prints `PROD synthetic booking passed` with the booking and ticket reference. The log never records the host address. `ci-results/` is git-ignored; attach evidence to the ticket instead.

PROD starts with its own data. The seed Job generates the fixed catalogue
without copying any data from DEV (DR-DATA-05).

## Environment differences from DEV

- `APP_ENV=production`
- `SEATLY_ENVIRONMENT=prod`
- `CONSUMER_NAME=ticket-worker-prod`
