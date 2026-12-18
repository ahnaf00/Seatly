# Seatly cost report

**Version 0.1 · 18 December 2026** · v0.1 adds the inventory, projection worksheet and security check sheet for D15-02 (#660628). The owner adds dated results on 22 December. The report is finalised for Checkpoint 4 on 24 December.

## 1. Purpose and scope

Confirm access boundaries and attributable monthly cost for one AWS PROD node in Singapore (`ap-southeast-1`), its supporting services and the Terraform state backend. DEV builds and monitors from a local Vagrant VM outside the AWS bill. The SRS assumes a personal Databricks Free Edition account is available. The project plan says “Databricks Free Edition and GitHub carry no charge.” The AWS storage, requests and transfer used to deliver the data are in scope. Sources: `docs/02-wbs.md:84`, `docs/04-technical-specification.md:15`, `docs/04-technical-specification.md:73`, `docs/srs/SRS.md:218`, `docs/03-project-plan.md:73`.

## 2. Requirements

Requirement text from `docs/srs/SRS.md:591–597`, `:625–626`, `:485–489` and `:496–497`. The project identifier in the SSM path is masked. The last column locates the evidence to collect.

| Requirement | SRS wording | Report section |
| --- | --- | --- |
| PLT-MH7-01 | “Secrets in SSM Parameter Store SecureString under `/<project>/seatly/...`, injected into Kubernetes Secrets by a boot script on the node (node role, decrypt on the project path only), with K3s `--secrets-encryption` on and restricted RBAC. Jenkins never handles secret values.” | §7.3 |
| PLT-MH7-02 | “Admin access only through SSM Session Manager. **No port 22** open. No SSH keys. IMDSv2 required.” | §7.2 |
| PLT-MH7-03 | “Separate IAM roles per duty (node, pipeline, export, backup, scheduler). Each carries the 5 tags and the permissions boundary. Each has a tested denied action.” | §7.1 |
| PLT-MH7-04 | “Kubernetes NetworkPolicies: default-deny in the namespace. Allow only the documented service-to-service and DB paths. Port-level rules: only `booking-service` and `booking-relay` reach `event-service` and `payment-service` on `8081`; a refused connection is tested.” | §7.5 |
| PLT-MH7-05 | “TLS on the public entry (private CA). The server certificate is re-issued at every start for the current public IP, signed by an intermediate CA held in SSM; the root CA key stays offline. EBS, S3 and backups encrypted at rest.” | §7.6 |
| PLT-MH7-06 | “`.gitignore` excludes `*.tfstate*`, `.env*`, kubeconfigs and keys. A secret scan runs in CI.” | §7.3 |
| PLT-MH7-07 | “Pods shall hold no AWS credentials: IMDSv2 with hop limit 1 keeps pods off the instance role. AWS-facing steps (raw upload, Files API push, backup upload, SSM reads) run as host systemd timers that assume the export or backup role. The in-cluster CronJob only writes the extract or dump to a node-local path.” | §7.7 |
| PLT-MH9-02 | “Cost Explorer (filtered by Owner tag) checked ≥ 2×/week, recorded in Redmine. Monthly projection kept current.” | §4–5 |
| PLT-MH9-03 | “ECR lifecycle policy, 7-day logs, gp3 ≤ 30 GB, no EIP/NAT/LB.” | §3, §6 |
| NFR-CST-01 | “Monthly PROD estimate ≈ **USD 19** at 20 days × 8 h ([PP]). Cost Explorer is checked ≥ twice a week and recorded.” | §4–5 |
| NFR-CST-02 | “EC2 is stopped outside service hours, at weekends and on holidays (16 and 25 Dec) automatically.” | §4, §6 |
| NFR-SEC-01 | “No secrets in Git, images, manifests, Terraform state, Jenkins output or evidence. Gitleaks or equivalent scan passes.” | §7.3 |
| NFR-SEC-02 | “Images shall be minimal, multi-stage, non-root (`runAsNonRoot`, read-only root FS where feasible, dropped capabilities).” | §7.3 |
| NFR-SEC-03 | “Trivy gate: no unapproved Critical/High findings. Exceptions are time-limited with owner and compensating control in the triage table.” | §7.3 |
| NFR-SEC-04 | “Public exposure limited to 443 from approved CIDRs. 22, 6443, 5432, 6379, Jenkins, Grafana and metrics are closed publicly.” | §7.2 |
| NFR-SEC-05 | “Least privilege per stage: node role, pipeline role, export role, backup role, scheduler role. Each has a tested denied action.” | §7.1 |

## 3. Resource inventory

Declared quantities. Confirm deployment and usage in §6. Short source paths in this section are relative to `infra/terraform/`. Resource labels are Terraform addresses. For indexed resources, compare each instance. The five project tags are Name, Owner, Project, Environment and CostCenter (`prod/main.tf:10`, `prod/compute.tf:60`).

| Resource (Terraform address) | Purpose | Billing or reconciliation unit | Quantity | Hours or retention | Source file:line |
| --- | --- | --- | --- | --- | --- |
| `aws_instance.app`, `aws_launch_template.app` | Linux K3s node, t3a.medium (2 vCPU, 4 GiB) | Instance-hour, surplus CPU credit usage | 1 node, 1 template | Running hours (§4) | `prod/compute.tf:23,98`, `docs/04-technical-specification.md:15` |
| `aws_launch_template.app` root EBS mapping | OS and persistent data | gp3 GB-month, check provisioned IOPS and throughput | 1 encrypted 30 GiB root | Retained during stops, deleted on termination | `prod/compute.tf:41` |
| `aws_launch_template.app` primary interface | Auto-assigned public IPv4 | Address-hour | 1 ENI, 1 address while running | Released on stop | `prod/compute.tf:52`, `prod/README.md:226` |
| `aws_vpc.main`, `aws_internet_gateway.main`, `aws_subnet.public`, `aws_route_table.public`, `aws_route_table_association.public`, `aws_security_group.app` | Public subnet route and client ingress | Count, transferred GB by direction and destination | 1 each | Provisioned life | `prod/network.tf:1,8,13,21,31`, `prod/security.tf:8` |
| `aws_ecr_repository.app`, `aws_ecr_lifecycle_policy.app` | Private release images, immutable tags, scan on push | Stored GB-month, transfer GB, image count | 5 repositories, 1 policy each | Keep newest 10 images per repository, any tag status | `prod/ecr.tf:1,18`, `prod/iam.tf:6` |
| `module.state.aws_s3_bucket.this` (bootstrap root) | State and lockfile | GB-month including older versions, requests | 1 | Retained through teardown of other resources | `bootstrap/main.tf:19`, `prod/versions.tf:4` |
| `module.raw.aws_s3_bucket.this` | Dated booking extracts and manifests | GB-month including versions, requests, transfer GB | 1 | Retained across stops | `prod/main.tf:26` |
| `module.backup.aws_s3_bucket.this` | Daily recovery copies | GB-month including versions, requests, transfer GB | 1 | Retained across stops | `prod/backup.tf:6,34` |
| All three bucket modules | Block public access, versioning, SSE-S3 | Settings per bucket | 3 sets | Terraform prevent_destroy. No object expiry or bucket policy declared | `modules/protected-bucket/main.tf:20,29,37,45` |
| `aws_ssm_parameter.app`, `aws_ssm_parameter.databricks_token` | Application credentials and Files API credential | Standard parameter-month, API requests and applicable KMS requests | 10 + 1 SecureStrings | Retained across stops, default SSM key | `prod/secrets.tf:54,65`, `prod/README.md:36` |
| `aws_cloudwatch_log_group.app`, `aws_cloudwatch_log_group.power` | Application and scheduler logs | Ingested GB, stored GB-month | 2 | 7 days each | `prod/iam.tf:19`, `prod/schedule.tf:51`, `prod/bootstrap/cloudwatch-agent.sh:2` |
| `aws_cloudwatch_metric_alarm.cpu_high`, `aws_cloudwatch_metric_alarm.status_recover`, `aws_cloudwatch_metric_alarm.cpu_credits` | CPU, host recovery, surplus credits | Alarm metric-month | 3 | Provisioned life | `prod/alerts.tf:30,47,64` |
| `aws_sns_topic.alerts`, `aws_sns_topic_subscription.alerts_email` | Alarm notifications | Publish requests, deliveries | 1 topic, 1 subscription | Per notification | `prod/alerts.tf:17,23` |
| `aws_lambda_function.power` | Start or stop node | Requests, GB-seconds | 1 at 128 MB | Actual invocation duration, 30 s timeout | `prod/schedule.tf:99` |
| `aws_cloudwatch_event_rule.power`, `aws_cloudwatch_event_target.power`, `aws_lambda_permission.power` | Invoke scheduler | Scheduled events, invocations | 2 each | One start and one stop invocation per weekday, including holiday checks | `prod/schedule.tf:126,135,145`, `prod/README.md:232` |
| `aws_iam_role.node`, `aws_iam_role.pipeline`, `aws_iam_role.export`, `aws_iam_role.backup`, `aws_iam_role.power` | Separate duties | Role and policy count | 5 boundary-limited roles, 5 corresponding inline policies, 1 node instance profile and 1 Session Manager policy attachment | Provisioned life | `prod/iam.tf:25,40,46,54,110,125,139,213`, `prod/backup.tf:13,28`, `prod/schedule.tf:57,72` |
| `aws_iam_user.ci`, `aws_iam_user.alerts` and corresponding `aws_iam_user_policy` resources | CI promotion/deployment and alert publishing | Identity and policy count | 2 bounded users, 2 inline policies | Provisioned life | `prod/iam.tf:165,176`, `prod/alerts.tf:81,92` |

## 4. Monthly projection worksheet

USD. The plan uses **20 service days × 8 h = 160 h**, one public IPv4 while running and 30 GB of gp3 for a full month. Its engagement estimate covers **1–29 December**. It allows 12 working days at up to 10 h from D7 to D17 and on the presentation day. Disk is retained 9–29 December inclusive. Other engagement usage starts on D3. Planning inputs and pricing references: `docs/03-project-plan.md:53–75`, [AWS IPv4 pricing](https://aws.amazon.com/vpc/pricing/), [AWS Pricing Calculator](https://calculator.aws/), Academy AWS Guideline.

| Component | Illustrative scheduled month | Engagement estimate | Observed on 22 Dec |
| --- | --- | --- | --- |
| Linux On-Demand EC2 | 160 h × $0.060/h allowance = $9.60 | 120 h × $0.060/h = $7.20 | To record on 22 Dec |
| Public IPv4 | 160 h × $0.005/h = $0.80 | 120 h × $0.005/h = $0.60 | To record on 22 Dec |
| gp3 | 30 GB-month × $0.12 allowance = $3.60 | 30 GB × 21 days (≈ 0.7 month) × $0.12 = $2.52 | To record on 22 Dec |
| Other usage | $5 allowance for S3, ECR, CloudWatch, notifications, scheduling, transfer and incidental usage | $4 for state, raw and backup buckets, ECR, CloudWatch, SNS and scheduling | To record on 22 Dec |
| Total, excluding tax and credits | $9.60 + $0.80 + $3.60 + $5.00 = **$19.00** | $7.20 + $0.60 + $2.52 + $4.00 ≈ **$14.32** | To record on 22 Dec |

**Schedule basis.** Defaults are 09:00–18:00 Dhaka (03:00–12:00 UTC), Monday–Friday. Skip starts on 16 and 25 December. Evening stops still run. A node provisioned throughout December 2026 would have (23 weekdays − 2 holidays) × 9 h = **189 scheduled hours**. Restrict the calendar to actual provisioned dates. Check overrides, manual starts, holiday skips and early stops against instance history. The plan gives no 730 h scenario. Sources: `infra/terraform/prod/schedule.tf:1,13,25,126`, `infra/terraform/prod/README.md:232–234`.

**Owner calculation.** Record a dated Singapore Linux On-Demand quote for the observed instance type and confirm gp3 and IPv4 rates. For unit prices absent from the plan use **Rate to confirm on 22 Dec** ([AWS Pricing Calculator](https://calculator.aws/)). Use the inventory units for each service. Multiply projected running hours by instance count and compute rate, address-hours by IPv4 rate, and allocated GB by retained month fraction and gp3 rate. Add applicable surplus CPU charges and the sum of storage, requests, log ingestion, alarm metrics, notifications, invocation duration, transfer and other attributable usage × their respective rates. Replace the other-usage allowance once itemised. Count each charge once. **Reconciled monthly total: To calculate on 22 Dec.**

Use the following rows for the revised monthly estimate. Enter a dated rate for each applicable usage type and the evidence period for its quantity. Price storage over the retained fraction of the month. Project activity over the remaining scheduled days. Allocate transfer by billing service once.

| Charge | Monthly quantity × rate | Rate source | Observed on 22 Dec |
| --- | --- | --- | --- |
| Node and address | Projected running hours × observed instance count × Linux rate, plus address-hours × IPv4 rate | Dated Singapore quote and IPv4 pricing above | To record on 22 Dec |
| Root disk | Allocated GB × retained month fraction × gp3 rate. Add any billed extra IOPS or throughput. | Dated gp3 quote. Rate to confirm on 22 Dec for extras ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| Surplus CPU | Billed surplus vCPU-hours × credit rate | Rate to confirm on 22 Dec ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| S3 and ECR | Average retained GB × month fraction × service storage rate. Include S3 noncurrent versions. Add S3 request quantities by class × class rate. | Rate to confirm on 22 Dec ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| CloudWatch | Ingested GB × ingestion rate + stored GB-month × storage rate + alarm metric-months × alarm rate | Rate to confirm on 22 Dec ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| Notifications and scheduling | Publish requests, deliveries and applicable events × respective rates. Add Lambda requests × request rate and GB-seconds × duration rate. | Rate to confirm on 22 Dec ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| Parameters, key use and transfer | Applicable parameter-months, API requests, key requests and transferred GB × respective rates | Rate to confirm on 22 Dec ([AWS Pricing Calculator](https://calculator.aws/)) | To record on 22 Dec |
| Revised monthly total | Sum priced rows and reconciled incidental usage. Compare with $19.00. | To calculate on 22 Dec | To record on 22 Dec |

## 5. Cost Explorer check

On 22 Dec the owner opens Cost Explorer and selects the activated cost allocation tag **Owner** and the assigned value privately. Select daily granularity, group by **Service** and use unblended cost in USD. Select Singapore (`ap-southeast-1`). Start at 1 Dec and cover through 22 Dec (exclusive end 23 Dec for a half-open interval). Record the latest populated day and refresh time. For global or unallocated-region charges, repeat with the same tag and all regions. Reconcile the difference once. Compare tax and credits separately to the worksheet basis.

Save a masked view as `660628-cost-2026-12-22-daily`. Billing can lag usage. Identify incomplete days, pending tag activation or missing usage explicitly. Leave unavailable amounts pending. Record the dated check in Redmine at least twice each delivery week, including holiday weeks (`docs/03-project-plan.md:75`). Compare the period's billed spend with the same period's inventory estimate, then compare the monthly projection with §4's $19 plan.

| Date checked | Period | Cumulative spend (USD) | Projected monthly spend (USD) | Billing lag note | Variance against worksheet (USD and cause) |
| --- | --- | --- | --- | --- | --- |
| To record on 22 Dec | To record on 22 Dec | To record on 22 Dec | To record on 22 Dec | To record on 22 Dec | To record on 22 Dec |

## 6. Inventory reconciliation

On 22 Dec use the owner's read-only session in Singapore. Substitute approved identifiers privately. Start with the Owner tag key and narrow by the project's tags. Tag-key presence alone cannot establish ownership. Include the bootstrap root. Check for missing tags and untaggable children by matching their parent privately. Report only counts, settings, usage and differences. These commands are for the owner on the check date.

```sh
aws resourcegroupstaggingapi get-resources --region ap-southeast-1 --tag-filters Key=Owner 'Key=Project,Values=<project>' --query 'length(ResourceTagMappingList)'
aws ec2 describe-instances --region ap-southeast-1 --filters 'Name=tag:Project,Values=<project>' 'Name=tag-key,Values=Owner' --query 'Reservations[].Instances[].{Type:InstanceType,State:State.Name,HasPublicIPv4:PublicIpAddress!=`null`,Tokens:MetadataOptions.HttpTokens,Hops:MetadataOptions.HttpPutResponseHopLimit,HasKey:KeyName!=`null`}'
aws ec2 describe-volumes --region ap-southeast-1 --filters 'Name=tag:Project,Values=<project>' --query 'Volumes[].{Type:VolumeType,GiB:Size,Encrypted:Encrypted,IOPS:Iops,Throughput:Throughput}'
aws ec2 describe-addresses --region ap-southeast-1 --filters 'Name=tag:Project,Values=<project>' --query 'length(Addresses)'
aws ecr describe-repositories --region ap-southeast-1 --repository-names '<repository>' --query 'repositories[].{Immutable:imageTagMutability,Scan: imageScanningConfiguration.scanOnPush}'
aws ecr get-lifecycle-policy --region ap-southeast-1 --repository-name '<repository>' --query lifecyclePolicyText
aws ecr describe-images --region ap-southeast-1 --repository-name '<repository>' --query 'length(imageDetails)'
aws s3api list-buckets --query "length(Buckets[?starts_with(Name, '<project-prefix>')])"
aws s3api get-bucket-tagging --bucket '<bucket>' --query 'TagSet[].Key'
aws logs describe-log-groups --region ap-southeast-1 --log-group-name-prefix '<project-prefix>' --query 'logGroups[].{RetentionDays:retentionInDays,StoredBytes:storedBytes}'
```

Use service inventories to check for extras, including untagged EIPs, NAT gateways and load balancers attached to the project VPC. Expect zero of each. Match the automatic IPv4 on the instance separately. Verify candidate bucket and repository ownership privately. Compare each lifecycle rule, log retention, disk allocation and disk occupancy. List project alarm metrics, SNS subscription status, SSM parameter **metadata**, Lambda configuration (memory and timeout only), both EventBridge rules and targets, and bounded IAM identities against §3. Check scheduler outcomes and instance start/stop history for actual hours. Use billing usage types for GB-months, alarm-months, request counts, transfer, compute and credit charges. Record differences in units before converting to USD. A point-in-time count cannot establish billed hours or GB-months.

| Resource | In inventory | Found | Match | Note |
| --- | --- | --- | --- | --- |
| To record on 22 Dec | To record on 22 Dec | To record on 22 Dec | To record on 22 Dec | To record on 22 Dec |

Duplicate the row for each §3 resource and each unmatched billed item. Record the usage period and any missing tag or billing delay in Note.

## 7. Security checks

Owner check sheet for 22 Dec. Record pass, fail or unverified and the reason for each expectation. Use read-only metadata, policy simulation and dated test records. Carry gaps into §8. Substitute placeholders in a private session. Keep raw output out of the ticket.

### 7.1 Role denies and boundaries

For each duty use `aws iam get-role --role-name '<role>'` privately to compare trust, five tags and the attached academy boundary referenced by `infra/terraform/prod/main.tf:7`. Inspect inline and attached policies and the effective boundary version. The project references an external boundary. Its policy text is outside these Terraform roots. Compare the two users' boundaries and inline policies too. For each row run the following simulation with the indicated action and specific resource. Review missing context if present. A simulation records a policy decision without performing the action.

```sh
aws iam simulate-principal-policy --policy-source-arn '<role-arn>' --action-names '<action>' --resource-arns '<resource-arn>' --query 'EvaluationResults[].{Action:EvalActionName,Decision:EvalDecision,Missing:MissingContextValues}'
```

| Duty and source | Owner check | Expected decision | Evidence | Result |
| --- | --- | --- | --- | --- |
| Node, `prod/iam.tf:74–104` | Simulate ssm:GetParameter and ssm:GetParameters on a path outside PROD. Compare the managed Session Manager attachment and inline NotResource clause. | explicitDeny for both. KMS allow requires SSM, the PROD parameter context and the default SSM key alias. | 660628-sec-1 | To record on 22 Dec |
| Pipeline, `prod/iam.tf:125–163` | Simulate ssm:SendCommand on the node. Inspect MFA trust and image publishing scope. | Denied. Its inline grants cover ECR. | 660628-sec-2 | To record on 22 Dec |
| Export, `prod/iam.tf:110,213` | Simulate s3:PutObject outside orders/ and ssm:GetParameter for an unrelated parameter. Inspect conditional creates within orders/. | Both denied. Creates require If-None-Match set to an asterisk. Reads and listing are scoped. | 660628-sec-3 | To record on 22 Dec |
| Backup, `prod/backup.tf:13–39` | Simulate s3:GetObject on a daily backup. Inspect trust and allowed upload prefix. | Denied. Node can assume role for writes under daily/. | 660628-sec-4 | To record on 22 Dec |
| Scheduler, `prod/schedule.tf:57–88` | Simulate ec2:TerminateInstances on the scheduled node. | Denied. Start/stop of the one instance and writes to power logs are allowed by the inline policy. | 660628-sec-5 | To record on 22 Dec |

The node's out-of-path parameter statement is the explicit Deny in the project Terraform. For the other rows expect implicitDeny from missing grants, or explicitDeny if an effective policy supplies it. Record the actual decision. Check CI permissions against one instance and one command document, and the alert publisher against one topic (`prod/iam.tf:176`, `prod/alerts.tf:92`). Here and below, `prod/` in Terraform citations means `infra/terraform/prod/`.

### 7.2 Ingress and node access

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Inspect `aws ec2 describe-security-groups --region ap-southeast-1 --group-ids '<security-group-id>'` privately. Compare every inbound source and port against the authorised client list. Check all groups attached to the ENI. | Only TCP 443 from approved client CIDR(s) `<from terraform.tfvars, not recorded>`. Egress TCP 443 and 80. No public SSH, Kubernetes API, database, Redis, Jenkins, Grafana or metrics. | 660628-sec-6 | To record on 22 Dec |
| Check §6 instance metadata, SSM managed-node status and admin access records. | Session Manager admin access, no SSH key pair, IMDSv2 required and hop limit 1. | 660628-sec-7 | To record on 22 Dec |

Sources: `prod/security.tf:8–36`, `prod/compute.tf:34–38`, `docs/adr/0003-production-access-model.md:9–16`.

### 7.3 Secret handling and release checks

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Use SSM DescribeParameters filtered privately by project prefix. Inspect type, tier and key metadata only. Review ephemeral inputs, write-only value arguments, boot sync status, K3s encryption status and deployer Secret-read authorisation. | Eleven Standard SecureStrings. Runtime injection by node role on boot, encrypted Kubernetes Secrets, restricted RBAC. Ephemeral inputs and write-only arguments keep values out of state. | 660628-sec-8 | To record on 22 Dec |
| Check ignore rules using synthetic paths and the quiet tracked-source check below. Inspect redacted CI secret-scan status for Git, manifests and released image layers. Review Jenkins bindings and log-masking configuration. | Sensitive files excluded. No embedded secrets or values in output. Jenkins binds its own stage credentials and does not fetch application secrets. Record missing scan coverage explicitly. | 660628-sec-9 | To record on 22 Dec |
| Inspect released Dockerfiles, pod security contexts and the matching Trivy gate and triage record. | Minimal multi-stage images, non-root workloads, dropped capabilities and read-only root where feasible. No unapproved Critical/High finding. Exceptions have owner, expiry and control. | 660628-sec-10 | To record on 22 Dec |

From the repository root, use synthetic filenames with `git check-ignore --no-index`, e.g. `example.tfstate.backup`, `.env.local`, `kubeconfig-test`, `example.key` and `example.tfvars`. Check expected ignores for the local monitoring directory and export spool by path only. Use the following narrow indicator check on tracked build and deployment sources. Exit 1 means no match, 0 means review required, and a higher exit code means the check failed. Do not print matching lines. Use the full CI secret-scan verdict for broader coverage.

```sh
git grep -q -I -E '(AKIA|ASIA)[A-Z0-9]{16}|-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----' HEAD -- Jenkinsfile ':(glob)**/Dockerfile' ':(glob)deploy/kubernetes/**/*.yaml' ':(exclude,glob)**/kubeconfig*' ':(exclude,glob)**/*secret*.yaml'
```

Sources: `.gitignore:1–20,48–56`, `prod/secrets.tf:16,30,54,65`, `prod/bootstrap/node.sh.tftpl:68,135,146`, `prod/bootstrap/seatly-deployer.yaml:16–38`, `Jenkinsfile:47,65,109,137`. The image gate uses the vulnerability scanner (`infra/vagrant/jenkins/scan.py:38`). Obtain separate evidence for secret scanning.

### 7.4 Private data access

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| For each state, raw and backup bucket use s3api get-public-access-block, get-bucket-encryption, get-bucket-versioning and get-bucket-policy-status with `--bucket '<bucket>'`. Review any existing bucket policy privately, including cross-account grants. Check lifecycle configuration. | All four public blocks enabled, AES256, versioning enabled. The module declares no bucket policy or lifecycle expiry. Record NoSuchBucketPolicy distinctly from AccessDenied. Any live policy must preserve private access. | 660628-sec-11 | To record on 22 Dec |
| Inspect export role scope, private Volume grants for the Files API and job identity, dashboard sharing, and Silver/Gold schema metadata. Check PROD database Service types and ingress routes. | Raw S3 objects use `orders/date=YYYY-MM-DD/`. Same bytes pushed into private managed Volume. Dashboard owner-only unless manually shared, embedded credentials off. No name, email or phone in Silver/Gold. PostgreSQL and Redis are private ClusterIP services. | 660628-sec-12 | To record on 22 Dec |

Sources: `infra/terraform/modules/protected-bucket/main.tf:20–54`, `docs/04-technical-specification.md:73,192–193`, `data/export/README.md:33`, `data/databricks/README.md:15,36,52`. Inspect settings and aggregate counts only.

### 7.5 NetworkPolicies

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Compare deployed namespace policy selectors, ports and DB rules to `deploy/kubernetes/base/network-policies.yaml:4–194`. Review dated allowed and refused connection results for the deployed revision. | Default-deny ingress. Only documented service and DB paths. Only booking-service and booking-relay reach event-service and payment-service on 8081. A disallowed client has a recorded refusal. Record any monitoring exceptions separately. | 660628-sec-13 | To record on 22 Dec |

### 7.6 TLS and encryption at rest

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Review the TLS chain, trust result and current address match from an approved client. Compare issuance against last start, intermediate parameter metadata and offline root custody record. Check §6 EBS encryption and §7.4 backup bucket encryption. | Private CA chain validates for the current address after each start, intermediate in SSM, root key offline. Root disk, buckets and backups encrypted. Self-signed fallback or skipped verification leaves the TLS requirement open. | 660628-sec-14 | To record on 22 Dec |

Source: `docs/04-technical-specification.md:75,124`.

### 7.7 Pod and host identities

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Inspect workload identity references, host-network exceptions, CronJob specs, §6 metadata settings and timer status. Compare dated, redacted upload principal records with the expected duties. | Pods hold no AWS credentials. In-cluster jobs write local files only. Host performs boot-time parameter sync. Backup and export uploads use their own assumed roles. Verify raw and Files API handoff and timer completion before stop. | 660628-sec-15 | To record on 22 Dec |

Terraform lets the node assume backup. The export role trusts the MFA operator, and the technical specification records scheduled export as outstanding. Require deployed evidence for host export. Sources: `prod/iam.tf:101–104,110–123`, `prod/backup.tf:12–23`, `prod/bootstrap/node.sh.tftpl:118,148`, `docs/04-technical-specification.md:104,125`.

## 8. Reviewed risk list

Initial likelihood and impact are qualitative estimates for owner review. Record the review date, decision, residual risk and follow-up ticket in Status on 22 Dec.

| Risk and source | Likelihood | Impact | Mitigation or review action | Owner | Status |
| --- | --- | --- | --- | --- | --- |
| Default certificate and skipped trust check (`docs/04-technical-specification.md:124`) | High | High | Verify private CA issuance and trust after start. Keep open until evidenced. | Owner | To review on 22 Dec |
| Long-lived CI key can run commands as root (`docs/04-technical-specification.md:122–123`) | Medium | High | Check one-node/document scope, audit trail, 90-day rotation and deactivation outside releases. | Owner | To review on 22 Dec |
| Missing scheduled export or wrong upload identity (`docs/04-technical-specification.md:125`, `prod/iam.tf:122`) | High | High | Check timer history, trust and successful handoff before evening stop. | Owner | To review on 22 Dec |
| Running pods retain credentials after rotation (`docs/04-technical-specification.md:126`) | Medium | High | Review sync and workload restart evidence for the latest rotation. | Owner | To review on 22 Dec |
| Surplus CPU credits or retained versions increase spend (`prod/alerts.tf:64`, `docs/03-project-plan.md:75`) | Medium | Medium | Review the credit alarm, noncurrent storage and billed usage. Reprice the projection. | Owner | To review on 22 Dec |
| Billing lag understates recent usage (`docs/03-project-plan.md:75`) | Medium | Medium | Record latest billed day and reconcile again at the next dated check. | Owner | To review on 22 Dec |

## 9. Evidence and masking for #660628

Attach dated, masked evidence to the ticket. Use `660628-cost` for the daily view, reconciliation and projection, and the numbered `660628-sec-<n>` names in §7 for access checks. Show date, region, period, units, applied filter key, control tested and result. Preserve the role duty and decision only. Crop headers and filter chips containing identities. Mask account and resource IDs, ARNs, tag values, principal and resource names, email, endpoints, addresses and client CIDRs. Exclude raw rows, credentials, parameter values, key material, state, environment files and kubeconfigs. Inspect the rendered attachment before uploading. See NFR-SEC-01 in §2.

| D15-02 completion item | Ticket evidence due 22 Dec |
| --- | --- |
| Redacted access checks | §7 numbered results and masked attachments under §9 |
| Dated attributable spend | §5 dated daily view, period, cumulative spend and lag |
| Monthly projection reconciled to usage | §3 inventory, §6 actual usage and differences, §4 recalculation and §5 variance |
| Reviewed risk list | §8 dated decisions, owners and follow-ups |
