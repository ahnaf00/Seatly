# DEV virtual machine

**Purpose:** Rebuild the single-node Seatly DEV cluster from a Windows host.

**Owns:** The DEV VM, K3s installation, private registry, and DR-1 measurements.

**Talks to:** VirtualBox, Docker Engine, the DEV registry, and the K3s API.

**Tech:** Vagrant 2.4.9, VirtualBox 7.2.16, bento/ubuntu-24.04 202510.26.0 (amd64), K3s v1.37.3+k3s1, registry:2.8.3, busybox:1.36.1.

**Status:** Implemented — D5-01 (#660598)

**Requirements:** PLT-MH1-01, PLT-MH2-01.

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
