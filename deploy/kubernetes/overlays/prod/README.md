# PROD overlay

**Purpose:** Run the released Seatly workloads on the single PROD EC2 K3s node.

**Owns:** PROD runtime configuration, the PROD seed Job and the generated release component.

**Talks to:** The PROD K3s API through an SSM port-forward, ECR for application images and SSM Parameter Store through the node bootstrap.

**Tech:** K3s v1.37.3+k3s1 with secrets encryption, Kustomize.

**Status:** Implemented - D8-01 (#660605), D8-02 (#660606)

**Requirements:** C-06, PLT-MH1-02, PLT-MH1-03, PLT-MH2-04, PLT-MH4-02, PLT-MH7-01, DR-DATA-05.

This Kustomize overlay deploys the shared Seatly workloads to the
`seatly-prod` namespace on the production K3s node.

Node bootstrap creates the Namespace, the `seatly-deployer` ServiceAccount
and its RBAC bindings. The bootstrap service `seatly-secrets-sync.service`
loads SSM SecureStrings into Kubernetes Secrets. The overlay therefore
contains no Secret or Namespace manifests.

## Release

On the DEV VM, run `deploy/kubernetes/scripts/promote-to-ecr.sh` with the
Seatly pipeline role assumed. In the same shell, pass its promotion record
to the PROD release script.

```bash
bash deploy/kubernetes/scripts/prod-release.sh /path/to/promotion.json
```

The script verifies the five DEV application digests against the promotion
record and ECR, then writes the git-ignored `release/` component. PROD
pulls those same image digests from ECR (PLT-MH4-02).

### Tag the release

Tag the commit that `prod-release.sh` recorded and push the tag. Use the next free `v1.0.x` number.

```bash
git tag -a v1.0.0 -m "Seatly v1.0.0"
git push origin v1.0.0
```

### Open the API tunnel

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
