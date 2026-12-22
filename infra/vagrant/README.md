# DEV virtual machine

**Purpose:** Rebuild the single-node Seatly DEV cluster from a Windows host.

**Owns:** The DEV VM, K3s installation, private registry, DR-1 measurements, and Jenkins DEV pipeline.

**Talks to:** VirtualBox, Docker Engine, the DEV registry, and the K3s API.

**Tech:** Vagrant 2.4.9, VirtualBox 7.2.16, bento/ubuntu-24.04 202510.26.0 (amd64), K3s v1.37.3+k3s1, registry:2.8.3, busybox:1.36.1.

**Status:** Implemented — D6-02 (#660601)

**Requirements:** PLT-MH1-01, PLT-MH2-01, PLT-MH4-01 through PLT-MH4-03, PLT-MH4-06.

## Start DEV

Use Windows with Vagrant, VirtualBox, and kubectl on PATH. Allow 4 CPU threads,
8192 MB of guest RAM, about 25 GB of free disk, and internet access for downloads.
Quit Docker Desktop first to free host RAM. Hyper-V can remain active.
With Hyper-V active, VirtualBox runs the guest through the Windows hypervisor.
On a 4-core host, 4 guest CPUs can stall the guest and flip the node to
NotReady under load. Set `SEATLY_VM_CPUS` (1-4, default 4) before `vagrant up`
or `vagrant reload` to use fewer, for example `$env:SEATLY_VM_CPUS = "2"`.
Reserve 192.168.56.10 on the VirtualBox host-only network.

From the repository root in PowerShell:

```powershell
cd infra/vagrant
vagrant up --provider=virtualbox
vagrant port
kubectl --kubeconfig .kube/seatly-dev.yaml get nodes
```

The VM mounts the repository at `/seatly`. Guest HTTP and HTTPS ports 80 and 443
forward to localhost ports 8180 and 8443. Vagrant selects alternatives on a
collision. Use `vagrant port` for the actual mapping. ServiceLB is disabled.

The registry listens at `http://192.168.56.10:5000` and stores images under
`/var/lib/seatly-registry` on the guest disk. Destroying the VM removes its images.
The host admin kubeconfig is `infra/vagrant/.kube/seatly-dev.yaml` relative to
the repo root. Provisioning replaces it after a rebuild. Keep it private.

### NAT network

The base provisioner turns off IPv6 on the VirtualBox NAT interface and sets its DNS
servers to 8.8.8.8 and 1.1.1.1. VirtualBox NAT advertises IPv6 without a working
route, and DHCP can supply DNS servers from a previous host network. These conditions
caused intermittent Docker Hub image pull failures. The changes take effect at runtime,
and the generated Netplan configuration takes full effect at the next boot.

## Rebuild and measure

From `infra/vagrant`, run `.\scripts\rebuild.ps1`. It destroys the managed VM,
times the rebuild, checks Ready from Windows, and collects guest measurements.
By default it appends to `..\evidence\660598\rebuild-yyyyMMdd-HHmm.log`
relative to the repository root. Override the destination with `-LogPath`.

Use `vagrant provision` to repeat the checks on the running VM. The smoke test
pushes BusyBox, asks K3s to pull it, waits for the pod to succeed, and deletes it.
After `vagrant reload`, check Ready again and collect another sample with
`vagrant ssh -c "bash /seatly/infra/vagrant/scripts/measure-dr1.sh"`.
Completed Helm installer jobs are expected in kube-system.

## DR-1 measurements

| Measurement | Observed |
| --- | --- |
| Rebuild time (destroy + up) | |
| Time to Ready from start of up | |
| Idle memory used / total (MiB) | |
| Root disk used | |
| Ready after `vagrant reload` (result and elapsed time) | |

## Jenkins in DEV

1. On Windows, create a fine-grained GitHub token for this repository with read-only Contents access. Save the token alone as one line in the ignored file `infra/vagrant/.env.jenkins-github`. Keep the file private to your Windows account.
2. Quit Docker Desktop. From `infra/vagrant`, use `vagrant up` for a new guest, or `vagrant provision` for an existing guest. Repeat provisioning to import a replacement token. If the file is absent, Jenkins creates disabled jobs. The provisioner enables them when the token is supplied.
3. Before the first CI deployment, run the operator bootstrap documented in the [DEV overlay](../../deploy/kubernetes/overlays/dev/README.md). It prepares the namespace, Secrets, ingress controller and database infrastructure.
4. Open Jenkins at `http://192.168.56.10:8081` from the host. Sign in as `admin` using the generated password in `infra/vagrant/.kube/jenkins-admin`. Vagrant protects that directory on Windows. Port 8081 binds to the host-only guest address.
5. After the root Jenkinsfile is on main, merge a change into main. The `seatly-dev` job polls Git every two minutes. Open its build history for test counts, scan reports, manifests, the digest record and the runtime trace. Each job retains its last 20 builds and artifact sets.

Jenkins LTS 2.580.3 runs as a systemd service with Java 21, one executor and a 640 MiB heap limit. A host service gives Docker the same workspace paths as Jenkins. Builds check out their own sources under `/var/lib/jenkins/workspace`. The unit sets UMask 0077, so the Checkout stage restores group and other read access on the checkout; the built images run as a non-root user and must be able to read the copied source. The unit hides the operator mount and K3s admin configuration. Membership in the Docker group is root-equivalent and an accepted DEV-only risk. Restrict job configuration and trusted branch changes to workstation operators.

The provisioner verifies checksums for Jenkins, the complete plugin list in `jenkins/plugins.lock`, and Trivy 0.77.0. Trivy caches vulnerability databases in `/var/cache/seatly-trivy`. Configuration as Code sets controller security and capacity. The startup script imports credentials into the Jenkins credential store and defines the polling job and the separate `seatly-gate-demo` job. The latter reads `ci/660601-gate-demo` and cannot reach publishing through the supplied Jenkinsfile.

Each build creates disposable test dependencies. Each production image is built once, scanned locally, then published by short Git SHA. A registry tag with a different image configuration fails publication. The archived manifest bytes must hash to the registry digest. The smoke stage calls the public booking journey, then verifies private registry and pod image digests for all six application Deployments. Archive retention is separate from registry retention.

Trivy blocks unapproved High and Critical findings. An operator-approved entry in `jenkins/triage.json` identifies the service, finding, package, installed and fixed versions, decision, owner, due date, exposure, compensating control and evidence. Expired entries fail validation. Keep the JSON report and table with each reviewed build.

### Kubernetes permissions

The operator provisioner creates the `jenkins-deploy` ServiceAccount, its token, a Role and a RoleBinding in `seatly-dev`. The job obtains its deploy credential from Jenkins and verifies the API certificate against the guest CA. The operator owns Secrets, namespace creation and Traefik's HelmChartConfig.

| Resource | Verbs | Use |
| --- | --- | --- |
| Pods | list | Read running image IDs, revision labels and readiness. |
| Six named Deployments and two named StatefulSets | get, patch, list, watch | Apply changes and wait for named rollouts. |
| ConfigMaps | get, create, patch | Apply runtime configuration and content-hashed generated names. |
| Named Services, Ingress and NetworkPolicies | get, patch | Apply the existing DEV overlay. |
| expire-holds and scheduled-export CronJobs | get, patch | Apply scheduling configuration and enable cleanup after seeding. The export CronJob stays paused in DEV. |
| Jobs | create | Submit rendered migration and seed Jobs. Kubernetes RBAC cannot constrain create by name. |
| Four named release Jobs | get, list, watch, delete | Replace immutable Job specifications and wait for completion. |
