# 0003 — Production access model

**Version 1.0 · 22 December 2026**

**Status:** Accepted. Decided 9 December 2026 (#660603), recorded 14 December 2026.

## Context

PROD is one EC2 instance with a public address. It serves the customer site, and it also runs the Kubernetes API, the databases and the metrics endpoints. During the training project only approved people need to reach the site. PLT-MH7-02 requires administration through SSM Session Manager, with port 22 closed and no SSH keys.

## Decision

- **Site:** the security group allows inbound TCP 443 only, and only from the addresses in `allowed_ingress_cidrs`. The 21 December check found two approved single-address ranges. Terraform rejects an empty list and a `/0` network.
- **Administration:** use SSM Session Manager. Ports 22 and 6443 stay closed. An operator reaches the Kubernetes API through an SSM port-forward.
- **Deploys:** Jenkins uses SSM Run Command, described in [0002](0002-jenkins-ci-user.md). The deploy runs as the `seatly-deployer` ServiceAccount, which is limited to one namespace and cannot read Secrets.
- **Instance credentials:** IMDSv2 is required with a hop limit of 1, so ordinary pods cannot use the node role.

The security group rules are written inline because the trainee isolation policy denies separate tagged rules.

## Alternatives considered

- **HTTPS open to everyone:** anyone could view the demo, but a training system with a self-signed certificate would be exposed to the internet.
- **SSH from approved addresses:** it is familiar, but it needs an open port and key management, and PLT-MH7-02 rules it out.
- **VPN or bastion host:** it keeps the node private, but it adds cost and another component to maintain for a single node.

## Consequences

The public entry is one port for approved addresses. There are no SSH keys to manage or lose.

- A new viewer, or a changed workstation address, needs a reviewed Terraform change to `allowed_ingress_cidrs`. Someone with AWS access can use an SSM port-forward to port 443 instead.
- Administration depends on the SSM agent and outbound HTTPS. If either fails, there is no other way into the node, and recovery means replacing the instance and restoring the backup.
- IAM permissions for SSM now decide who has root on PROD, so they need the same care as SSH keys.
- TLS still uses the Traefik self-signed certificate. The private CA (PLT-MH7-05) is open work.

Review this decision before the site is opened to real customers.
