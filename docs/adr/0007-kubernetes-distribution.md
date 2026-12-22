# 0007 — Kubernetes distribution

**Version 1.0 · 22 December 2026**

**Status:** Accepted. DR-1 was decided in the technical specification (v1, design) and is built in DEV and PROD. Recorded 21 December 2026 (#660629).

## Context

DEV runs on a VM. The project allocation limits PROD to one EC2 node. The cluster must leave memory for the services and start again after a node reboot. Using the same distribution in DEV and PROD lets DEV exercise the same startup path. See `docs/04-technical-specification.md`, “Tool choices” and “Accepted decision records and validation”.

## Decision

Run one single-node K3s cluster in DEV and one in PROD. K3s uses one binary, has low memory use and starts as a systemd service. The DEV provisioner installs the K3s server and starts the service. The PROD bootstrap verifies the installer checksum, installs the server and enables the service at boot. See `infra/vagrant/provision/30-k3s.sh` (server installation) and `infra/terraform/prod/bootstrap/node.sh.tftpl` (K3s installation and service enablement).

## Alternatives considered

- **kind.** It adds a container-host layer on each node.
- **minikube and kubeadm.** Both were considered. K3s was chosen for its single binary, low memory use and restart behaviour in both environments.
- **EKS.** The project allocation rules out a managed EKS cluster.

See `docs/04-technical-specification.md`, “Tool choices” and “Accepted decision records and validation”.

## Consequences

The control plane and workloads share memory on each node. A PROD node reboot interrupts all services until the node and its workloads recover. There is no second PROD node to take traffic. See `docs/04-technical-specification.md`, “Architecture v2 (as built)”.

## Evidence

- **PROD memory.** On 10 December the node used 1710–1734 MiB at idle. During the booking-service surge rollout, use peaked at 1745 MiB of 3844 MiB (45%), with 2098 MiB available. See `docs/04-technical-specification.md`, “Measured capacity (D9-01)”.
- **Node reboot (#660625).** On 21 December HTTPS recovered in about 89 s. A gap before the healthy probes makes this an upper bound. The confirmed records matched and data loss was 0 s. The automatic certificate check after boot (NFR-AVL-03) remains unverified. See `docs/07-recovery.md`, “Evidence and results”.
- **Full PROD rebuild time (#660626).** On 22 December a new K3s node was ready 1 min 35 s after failure start. A fresh booking had its ticket after 24 min 46 s, within the 60-minute target. See `docs/07-recovery.md`, “Rebuild evidence and results”.
