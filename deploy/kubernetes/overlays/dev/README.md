# DEV overlay

**Purpose:** Run and verify the public booking journey on the Seatly DEV VM.

**Owns:** Private release registry references, DEV configuration, credentials and demo data.

**Talks to:** The Vagrant K3s node, Traefik and the private registry at 192.168.56.10:5000.

**Tech:** K3s v1.37.3+k3s1 and its bundled kubectl/Kustomize.

**Status:** Implemented — D6-01 (#660600)

**Requirements:** PLT-MH1-01, PLT-MH1-03, PLT-MH2-04, PLT-MH3-01 through PLT-MH3-05.

## Build and deploy

From the repository root in Windows PowerShell, quit Docker Desktop and run:

```powershell
cd infra/vagrant
vagrant up
vagrant port
vagrant ssh -c "bash /seatly/deploy/kubernetes/scripts/dev-build-push.sh"
vagrant ssh -c "bash /seatly/deploy/kubernetes/scripts/dev-deploy.sh"
cd ../..
```

The build uses the committed application sources from the mounted checkout.
It publishes five linux/amd64 images tagged with the short commit SHA and reads
each manifest digest from the private registry. It resolves exact upstream
version tags for PostgreSQL, Redis and the nginx exporter to linux/amd64 manifests.
The ignored `release/` directory contains the Kustomize image substitutions and
`APP_REVISION`. Build once before invoking `kubectl apply -k`. The DEV workload
overlay and the release Jobs use the same component. A fresh checkout can
regenerate it with the same script.

The deploy script creates the namespace and credentials, configures the bundled
Traefik chart with a ClusterIP Service and guest host ports 80/443, and applies
the overlay. It waits for both StatefulSets, runs the three migrations one at a
time, seeds demo events, and checks all six Deployments. The seed uses the
production event image and can run again safely. The five-minute hold cleanup
is enabled after a successful seed and allows one run at a time.

## Credentials

The first deploy fills missing entries in `secrets.env` with random values.
To supply initial values, copy `secrets.env.example` to `secrets.env` first.
Both the real file and generated metadata stay outside Git. Keep the original
secret file with the DEV data. Restoring PVCs requires the same database logins,
Redis credentials and ticket signing key. The script sends Secrets directly
to kubectl and exposes only the keys each workload needs. D8-01 sources PROD
credentials from SSM under `/trainee-30248/seatly/`.

## Verify

Set the base URL to the actual host HTTP port printed by `vagrant port`. From the
repo root, use the host kubeconfig and an evidence folder outside the checkout:

```powershell
$base = 'http://127.0.0.1:2200' # substitute the reported port for guest 80
$evidence = '../evidence/660600'
kubectl --kubeconfig infra/vagrant/.kube/seatly-dev.yaml -n seatly-dev get pods,svc,ingress,pvc
python deploy/kubernetes/scripts/verify-dev.py --base-url $base --evidence $evidence
```

The verification script creates a synthetic booking, repeats checkout and records
the ticket. It replaces the DEV PostgreSQL and Redis pods (their PVCs persist),
checks the same records and counts, tests denied traffic, runs a cleanup Job
and saves the image IDs and resource totals. Run it while other clients are idle
so before/after record counts are comparable. The browser suite accepts
`E2E_BASE_URL` and, for its authenticated admin cases, `E2E_ADMIN_TOKEN`.
Run `npm ci`, `npx playwright install chromium` and `npm run test:e2e` from
`apps/seatly-web` with those variables set. Keep admin credentials out of logs.
