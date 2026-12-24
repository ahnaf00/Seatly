# Seatly cost report

**Version 0.4 · 24 December 2026** · Records the second Week 4 Cost Explorer check (#660628, #660631).

**Version 0.3 · 22 December 2026** · Repairs technical specification references and updates risk disclosures (#660630).

**Version 0.2 · 21 December 2026** · v0.1 (18 December) added the inventory, projection worksheet and security check sheet for D15-02 (#660628). v0.2 adds the dated cost, inventory and security results of 21 December. The report is finalised for Checkpoint 4 on 24 December.

## 1. Purpose and scope

Confirm access boundaries and attributable monthly cost for one AWS PROD node in Singapore (`ap-southeast-1`), its supporting services and the Terraform state backend. DEV builds and monitors from a local Vagrant VM outside the AWS bill. The SRS assumes a personal Databricks Free Edition account is available. The project plan says “Databricks Free Edition and GitHub carry no charge.” The AWS storage, requests and transfer used to deliver the data are in scope. Sources: `docs/02-wbs.md:84`, [Architecture v2](04-technical-specification.md#architecture-v2-as-built), `docs/srs/SRS.md:218`, `docs/03-project-plan.md:73`.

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

Declared quantities. Deployment and usage were confirmed on 21 December (see §6). Short source paths in this section are relative to `infra/terraform/`. Resource labels are Terraform addresses. For indexed resources, compare each instance. The five project tags are Name, Owner, Project, Environment and CostCenter (`prod/main.tf:10`, `prod/compute.tf:60`).

| Resource (Terraform address) | Purpose | Billing or reconciliation unit | Quantity | Hours or retention | Source file:line |
| --- | --- | --- | --- | --- | --- |
| `aws_instance.app`, `aws_launch_template.app` | Linux K3s node, t3a.medium (2 vCPU, 4 GiB) | Instance-hour, surplus CPU credit usage | 1 node, 1 template | Running hours (§4) | `prod/compute.tf:23,98`, [Architecture v2](04-technical-specification.md#architecture-v2-as-built) |
| `aws_launch_template.app` root EBS mapping | OS and persistent data | gp3 GB-month, check provisioned IOPS and throughput | 1 encrypted 30 GiB root | Retained during stops, deleted on termination | `prod/compute.tf:41` |
| `aws_launch_template.app` primary interface | Auto-assigned public IPv4 | Address-hour | 1 ENI, 1 address while running | Released on stop | `prod/compute.tf:52`, `prod/README.md:226` |
| `aws_vpc.main`, `aws_internet_gateway.main`, `aws_subnet.public`, `aws_route_table.public`, `aws_route_table_association.public`, `aws_security_group.app` | Public subnet route and client ingress | Count, transferred GB by direction and destination | 1 each | Provisioned life | `prod/network.tf:1,8,13,21,31`, `prod/security.tf:8` |
| `aws_ecr_repository.app`, `aws_ecr_lifecycle_policy.app` | Private release images, immutable tags, scan on push | Stored GB-month, transfer GB, image count | 6 repositories, 1 policy each | Keep newest 10 images per repository, any tag status | `prod/ecr.tf:1,18`, `prod/iam.tf:6` |
| `module.state.aws_s3_bucket.this` (bootstrap root) | State and lockfile | GB-month including older versions, requests | 1 | Retained through teardown of other resources | `bootstrap/main.tf:19`, `prod/versions.tf:4` |
| `module.raw.aws_s3_bucket.this` | Dated booking extracts and manifests | GB-month including versions, requests, transfer GB | 1 | Retained across stops | `prod/main.tf:26` |
| `module.backup.aws_s3_bucket.this` | Daily recovery copies | GB-month including versions, requests, transfer GB | 1 | Retained across stops | `prod/backup.tf:6,34` |
| All three bucket modules | Block public access, versioning, SSE-S3 | Settings per bucket | 3 sets | Terraform prevent_destroy. No object expiry or bucket policy declared | `modules/protected-bucket/main.tf:20,29,37,45` |
| `aws_ssm_parameter.app`, `aws_ssm_parameter.databricks_token` | Application credentials and Files API credential | Standard parameter-month, API requests and applicable KMS requests | 11 application SecureStrings + 1 token | Retained across stops, default SSM key | `prod/secrets.tf:54,65`, `prod/README.md:36` |
| `aws_cloudwatch_log_group.app`, `aws_cloudwatch_log_group.power` | Application and scheduler logs | Ingested GB, stored GB-month | 2 | 7 days each | `prod/iam.tf:19`, `prod/schedule.tf:51`, `prod/bootstrap/cloudwatch-agent.sh:2` |
| `aws_cloudwatch_metric_alarm.cpu_high`, `aws_cloudwatch_metric_alarm.status_recover`, `aws_cloudwatch_metric_alarm.cpu_credits` | CPU, host recovery, surplus credits | Alarm metric-month | 3 | Provisioned life | `prod/alerts.tf:30,47,64` |
| `aws_sns_topic.alerts`, `aws_sns_topic_subscription.alerts_email` | Alarm notifications | Publish requests, deliveries | 1 topic, 1 subscription | Per notification | `prod/alerts.tf:17,23` |
| `aws_lambda_function.power` | Start or stop node | Requests, GB-seconds | 1 at 128 MB | Actual invocation duration, 30 s timeout | `prod/schedule.tf:99` |
| `aws_cloudwatch_event_rule.power`, `aws_cloudwatch_event_target.power`, `aws_lambda_permission.power` | Invoke scheduler | Scheduled events, invocations | 2 each | One start and one stop invocation per weekday, including holiday checks | `prod/schedule.tf:126,135,145`, `prod/README.md:232` |
| `aws_iam_role.node`, `aws_iam_role.pipeline`, `aws_iam_role.export`, `aws_iam_role.backup`, `aws_iam_role.power` | Separate duties | Role and policy count | 5 boundary-limited roles, 5 corresponding inline policies, 1 node instance profile and 1 Session Manager policy attachment | Provisioned life | `prod/iam.tf:25,40,46,54,110,125,139,213`, `prod/backup.tf:13,28`, `prod/schedule.tf:57,72` |
| `aws_iam_user.ci`, `aws_iam_user.alerts` and corresponding `aws_iam_user_policy` resources | CI promotion/deployment and alert publishing | Identity and policy count | 2 bounded users, 2 inline policies | Provisioned life | `prod/iam.tf:165,176`, `prod/alerts.tf:81,92` |

## 4. Monthly projection worksheet

USD. The plan uses **20 service days × 8 h = 160 h**, one public IPv4 while running and 30 GB of gp3 for a full month. Its engagement estimate covers **1–29 December**. It allows 12 working days at up to 10 h from D7 to D17 and on the presentation day. Disk is retained 9–29 December inclusive. Other engagement usage starts on D3. Planning inputs and pricing references: `docs/03-project-plan.md:53–75`, [AWS IPv4 pricing](https://aws.amazon.com/vpc/pricing/), [AWS Pricing Calculator](https://calculator.aws/), Academy AWS Guideline.

| Component | Illustrative scheduled month | Engagement estimate | Observed 1–21 Dec |
| --- | --- | --- | --- |
| Linux On-Demand EC2 | 160 h × $0.060/h allowance = $9.60 | 120 h × $0.060/h = $7.20 | 58.48 h × $0.0472/h = $2.7603 |
| Public IPv4 | 160 h × $0.005/h = $0.80 | 120 h × $0.005/h = $0.60 | 58.57 h × $0.005/h = $0.2928 |
| gp3 | 30 GB-month × $0.12 allowance = $3.60 | 30 GB × 21 days (≈ 0.7 month) × $0.12 = $2.52 | 11.00 GB-month × $0.096/GB-month = $1.0560 |
| Other usage | $5.00 allowance for S3, ECR, CloudWatch, notifications, scheduling, transfer and incidental usage | $4.00 for state, raw and backup buckets, ECR, CloudWatch, SNS and scheduling | 0.2249 GB-month of storage, 297 writes, 815 reads and data transfer at billed rates (detail below). Total less compute, address and gp3 = $0.02. |
| Total, excluding tax and credits | $9.60 + $0.80 + $3.60 + $5.00 = **$19.00** | $7.20 + $0.60 + $2.52 + $4.00 ≈ **$14.32** | **$4.1333** |

**Schedule basis.** Defaults are 09:00–18:00 Dhaka (03:00–12:00 UTC), Monday–Friday. Skip starts on 16 and 25 December. Evening stops still run. A node provisioned throughout December 2026 would have (23 weekdays − 2 holidays) × 9 h = **189 scheduled hours**. The bill shows 3.11 h on 9 Dec and 10.37 h on 11 Dec. Normal workdays (10, 14, 15, 17 and 18 Dec) each had 9.00 h. The weekends (12–13 and 19–20 Dec) and the holiday (16 Dec) had 0 h. The plan gives no 730 h scenario. Sources: `infra/terraform/prod/schedule.tf:1,13,25,126`, `infra/terraform/prod/README.md:232–234`.

**Rates used.** The rates come from the 21 December bill. No price-list quote was used for the projection. Each charge is counted once. The alarm list price on 15 December was $0.10 per alarm per month, or $0.30 for three. Usage was within the shared free tier.

The projection uses 160 running hours and a full month of disk storage.

| Charge | Monthly quantity × rate | Rate source | Observed 1–21 Dec |
| --- | --- | --- | --- |
| Node and address | 160 h × $0.0472/h = $7.55 for compute. 160 h × $0.005/h = $0.80 for IPv4. | Billed rate, 21 Dec | 58.48 compute hours ($2.7603) and 58.57 address-hours ($0.2928) |
| Root disk | 30 GB-month × $0.096/GB-month = $2.88 | Billed rate, 21 Dec | 11.00 GB-month ($1.0560). No extra IOPS or throughput charge. |
| Surplus CPU | $0.00 at measured usage | Billed rate, 21 Dec | No surplus credit line ($0.00). |
| S3 and ECR | About $0.10 at measured storage and request levels | Billed rate, 21 Dec | 0.2249 GB-month of storage ($0.0223). S3 had 297 write-class and 815 read-class requests ($0.0015). |
| CloudWatch | Three alarms within the shared free tier. Logs and alarms project to $0.00. | Billed rate, 21 Dec | Alarms $0.00. Log ingestion $0.0000. |
| Notifications and scheduling | $0.00 at measured usage | Billed rate, 21 Dec | 26 SNS email deliveries, 20 Lambda requests and 3.046 GB-seconds ($0.00). |
| Parameters, key use and transfer | Standard parameters and the managed key cost $0.00. Transfer rounds to $0.00 at measured usage. | Billed rate, 21 Dec | No SSM or KMS charge. Internet transfer was 0.0335 GB ($0.00), regional transfer was 0.1342 GB ($0.0003) and cross-region transfer was 0.0010 GB ($0.0001). |
| Revised monthly total | **$16.23** with the $5.00 allowance, about **$11.33** at measured usage, against **$19.00** planned | Billed rate, 21 Dec | **$4.1333** |

**Result.** The standard month is $2.77 below plan with the allowance. The lower compute rate saves $2.05 and the lower disk rate saves $0.72. For 1–29 December, 58.48 h billed plus 54 h still scheduled gives 112.48 h. The projected cost is about $7.84 against $14.32 planned, or about $11.79 with the $4.00 allowance.

## 5. Cost Explorer check

At 07:51 UTC on 21 December, the owner read daily unblended USD costs by service with a read-only command-line request. The Owner tag filter covered all regions from 1 to 21 December. The AWS check also grouped usage by type. No separate tax or credit line appeared. All 21 days were estimated. The latest billed day was 20 December and was only partly billed. No cost had appeared for 21 December. Evidence: `660628-cost-2026-12-21-daily`.

| Service | Billed (USD) |
| --- | --- |
| EC2 compute | 2.7603 |
| EC2 other (gp3 and transfer) | 1.0563 |
| VPC (public IPv4) | 0.2928 |
| ECR | 0.0223 |
| S3 | 0.0015 |
| CloudWatch, SNS and Lambda | 0.0000 |
| **Total** | **4.1333** |

The rounded service amounts sum to $4.1332. The billed total is $4.1333. The owner records a dated check in Redmine at least twice each delivery week, including holiday weeks (`docs/03-project-plan.md:75`).

At 04:38 UTC (10:38 Dhaka) on 24 December 2026, Cost Explorer showed daily unblended USD costs by service for 1–23 December with the Owner tag filter. All 23 days were still estimated. No cost had appeared for 24 December. The evidence is in `660631-cost-2026-12-24-daily`.

| Service | Estimated (USD) |
| --- | --- |
| EC2 compute | 4.0628 |
| EC2 other (gp3 and transfer) | 1.3022 |
| VPC (public IPv4) | 0.4370 |
| ECR | 0.0305 |
| S3 | 0.0022 |
| CloudWatch, SNS and Lambda | 0.0001 |
| **Total** | **5.8348** |

| Date checked | Period | Cumulative spend (USD) | Projected monthly spend (USD) | Billing lag note | Variance against worksheet (USD and cause) |
| --- | --- | --- | --- | --- | --- |
| 14 Dec | 1–14 Dec | 1.59 | 16.23 | 14 Dec partly billed | −2.77 against 19.00. Lower compute and disk rates, with the 5.00 allowance. |
| 15 Dec | 1–14 Dec | 2.15 | 16.67 | Through 14 Dec | −2.33 against 19.00. An extra 0.44 for alarms, logs and SNS reduced the projected saving. |
| 17 Dec | 1–16 Dec | 2.79 | 16.67 | 16 Dec disk partly billed | −2.33 against 19.00. The projection kept the same 0.44 upper bound. |
| 21 Dec | 1–21 Dec | 4.13 | 16.23 with allowance, about 11.33 at measured usage | 20 Dec partly billed. No cost yet for 21 Dec. | −2.77 against 19.00. The 5.00 allowance covers alarms, logs and SNS, billed at 0.00, so the extra 0.44 was dropped. Through 20 Dec, compute, address and disk cost 5.12 at plan rates and 4.11 on the bill. Lower compute and disk rates account for the −1.01 difference. |
| 24 Dec | 1–23 Dec | 5.83 | 16.23 with allowance | All 23 days estimated. No cost yet for 24 Dec. | −2.77 against 19.00. Spend stays within the 14.32 engagement plan. |

The second Week 4 check was recorded on 24 December before the freeze.

## 6. Inventory reconciliation

The owner ran a read-only check in Singapore at 07:37 UTC on 21 December (`660628-aws-checks`). It reports counts and settings only. The main commands are shown below.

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

The Owner tag covered 37 resources. By service, there were 3 CloudWatch alarms, 9 EC2 and network resources, 5 ECR repositories, 2 EventBridge rules, 1 Lambda function, 2 log groups, 3 S3 buckets, 1 SNS topic and 11 SSM parameters. The check found 0 Elastic IPs, NAT gateways, load balancers, snapshots or unattached volumes. No resource was missing or extra.

| Resource | In inventory | Found | Match | Note |
| --- | --- | --- | --- | --- |
| Node and launch template | 1 node, 1 template | 1 running node, 1 template | Yes | t3a.medium, 58.48 h billed. No key pair. IMDSv2 required with hop limit 1. |
| Root disk | 1 gp3 volume | 1 encrypted gp3 volume | Yes | 30 GiB, 3000 IOPS, 125 MiB/s. Disk use was 27%. Billed storage was 11.00 GB-month. |
| Primary interface | 1 interface, 1 public IPv4 while running | 1 interface, 1 public IPv4 | Yes | 58.57 address-hours billed. |
| Network | 1 VPC, subnet, security group, internet gateway, route table and association | 1 each of the five tagged resources | Yes | The route table association was untagged and was not listed separately. |
| Image repositories | 5 repositories, 1 policy each | 5 repositories | Yes | Immutable tags, scan on push, newest 10 images kept per repository. The 39 images used about 1.92 GB. Each latest scan was complete with 0 findings. |
| State bucket | 1 | 1 | Yes | 2 current versions (0.19 MB), 55 older versions (1.68 MB) and 41 delete markers. Older versions and markers have no expiry. |
| Raw bucket | 1 | 1 | Yes | 10 objects, 30,549 bytes across 4 order dates, all under `orders/date=`. |
| Backup bucket | 1 | 1 | Yes | 70 objects, 767,365 bytes under `daily/`. Newest copy on 21 Dec at 05:53 UTC. Copies accumulate without expiry (restore ticket #660624). |
| Bucket settings | 3 sets | 3 sets | Yes | Public access blocked, versioning on, AES256. No bucket policy or lifecycle rule. AWS does not show the Terraform `prevent_destroy` setting. |
| Parameters | 10 + 1 | 10 + 1 | Yes | All Standard SecureStrings with the default SSM key. Billed $0.00. |
| Log groups | 2 | 2 | Yes | Both retain 7 days. Application logs used 15.60 MB and power logs used 0.01 MB. |
| Alarms | 3 | 3 | Yes | All OK with actions enabled. Billed $0.00. |
| Notifications | 1 topic, 1 subscription | 1 topic, 1 confirmed subscription | Yes | 26 email deliveries. |
| Power function | 1 | 1 active | Yes | 128 MB, 30 s timeout. 20 billed requests and 0 errors. |
| Schedule | 2 rules, 2 targets, 2 invoke permissions | 2 enabled rules, 1 target each | Yes | Invoke permissions were not listed separately. Weekday start 03:00 UTC, stop 12:00 UTC. Two calls per normal weekday, none at weekends. Setup had 5 calls on 9 Dec and 3 on 10 Dec. Both calls ran on the 16 Dec holiday. The node stayed off (0 h billed). |
| Roles | 5 roles, 1 instance profile | 5 roles | Yes | Each had the boundary, five tags and one inline policy. The node role had one managed policy. The profile was not listed separately. SSM Online confirmed it worked. |
| Users | 2 | 2 | Yes | Each had the boundary, five tags, one inline policy, one active key and no console password. |

Data transfer within and between AWS regions cost about $0.0004 and has no separate row in §3.

## 7. Security checks

Read-only checks ran on 21 December 2026. In UTC, AWS (07:37) had 118 pass, 0 fail and 18 unverified, the policy check (07:47) had 27 pass, 0 fail and 8 unverified, and the PROD node (07:43) had 60 pass, 4 fail and 1 unverified. Results below are pass, fail, partly verified or unverified, with gaps carried into §8 and raw output kept out of the ticket.

### 7.1 Role denies and boundaries

The trainee login could not run policy simulation (AccessDenied), leaving all 18 AWS simulations unverified. The live inline policies, attached policy and boundary were read and evaluated locally in IAM order (explicit deny, allow, implicit deny). All five roles and both users had the boundary, five tags and one inline policy. Only the node had a managed policy (Session Manager). Trust matched each duty, including EC2 for the node and Lambda for the scheduler. No inline grant allowed all actions or all actions in a service. Wildcard resources appeared only where required. See `infra/terraform/prod/main.tf:7`.

| Duty and source | Owner check | Expected decision | Evidence | Result |
| --- | --- | --- | --- | --- |
| Node, `prod/iam.tf:74–104` | Evaluate ssm:GetParameter and ssm:GetParameters on a path outside PROD. Compare the managed Session Manager attachment and inline NotResource clause. | explicitDeny for both. KMS allow requires SSM, the PROD parameter context and the default SSM key alias. | `660628-policy-checks`, sec-1 | **Pass.** Both out-of-path reads returned explicitDeny. GetParameters inside the path was allowed. |
| Pipeline, `prod/iam.tf:125–163` | Evaluate ssm:SendCommand on the node. Inspect MFA trust and image publishing scope. | Denied. Its inline grants cover ECR. | `660628-policy-checks`, sec-2 | **Pass.** SendCommand returned implicitDeny. Project PutImage was allowed and MFA trust was present. |
| Export, `prod/iam.tf:110,213` | Evaluate s3:PutObject outside orders/ and ssm:GetParameter for an unrelated parameter. Inspect conditional creates within orders/. | Both denied. Creates require If-None-Match set to an asterisk. Reads and listing are scoped. | `660628-policy-checks`, sec-3 | **Pass.** Both requests returned implicitDeny. Under orders/, PutObject was allowed with If-None-Match set to an asterisk and returned implicitDeny for a missing or different value. |
| Backup, `prod/backup.tf:13–39` | Evaluate s3:GetObject on a daily backup. Inspect trust and allowed upload prefix. | Denied. Node can assume role for writes under daily/. | `660628-policy-checks`, sec-4 | **Pass.** GetObject returned implicitDeny and PutObject was allowed under daily/. The role trusts the node. |
| Scheduler, `prod/schedule.tf:57–88` | Evaluate ec2:TerminateInstances on the scheduled node. | Denied. Start/stop of the one instance and writes to power logs are allowed by the inline policy. | `660628-policy-checks`, sec-5 | **Pass.** TerminateInstances returned implicitDeny. StartInstances was allowed on the scheduled instance. |

Here and below, `prod/` in Terraform citations means `infra/terraform/prod/`.

The CI user could send commands with one document on one instance. TerminateInstances and GetParameter returned implicitDeny. The alert publisher could publish to the project topic only. Publishing to another topic returned implicitDeny (`prod/iam.tf:176`, `prod/alerts.tf:92`). Each user had one active key, no groups and no console password.

Only the node's two out-of-path reads returned explicitDeny. All other denials were implicitDeny. Eight allowed-action combinations with the boundary remain unverified. Six used policy variables and two used an unsupported condition. The boundary can only narrow grants, so the denials stand. The backup upload, CI release, alerts and scheduled starts and stops confirmed access in use. No denied action was attempted for real.

### 7.2 Ingress and node access

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Inspect `aws ec2 describe-security-groups --region ap-southeast-1 --group-ids '<security-group-id>'` privately. Compare every inbound source and port against the authorised client list. Check all groups attached to the ENI. | Only TCP 443 from approved client CIDR(s) `<from terraform.tfvars, not recorded>`. Egress TCP 443 and 80. No public SSH, Kubernetes API, database, Redis, Jenkins, Grafana or metrics. | `660628-aws-checks`, sec-6 | **Pass.** One group allowed inbound TCP 443 from two single-address ranges only and outbound TCP 80 and 443. It blocked external access to listening ports 22, 6443 and 10250. |
| Check §6 instance metadata, SSM managed-node status and admin access records. | Session Manager admin access, no SSH key pair, IMDSv2 required and hop limit 1. | `660628-aws-checks`, sec-7 | **Pass.** SSM was Online with no key pair, IMDSv2 required and hop limit 1. Admin access used Session Manager on 21 Dec. |

Sources: `prod/security.tf:8–36`, `prod/compute.tf:34–38`, `docs/adr/0003-production-access-model.md:9–16`.

### 7.3 Secret handling and release checks

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Use SSM DescribeParameters filtered privately by project prefix. Inspect type, tier and key metadata only. Review ephemeral inputs, write-only value arguments, boot sync status, K3s encryption status and deployer Secret-read authorisation. | Eleven Standard SecureStrings. Runtime injection by node role on boot, encrypted Kubernetes Secrets, restricted RBAC. Ephemeral inputs and write-only arguments keep values out of state. | `660628-aws-checks` and `660628-node-checks`, sec-8 | **Pass.** All 11 parameters (10 application, one token) were Standard SecureStrings with the default SSM key. Kubernetes Secrets encryption was enabled, but the active key type was unverified. The deployer could patch deployments but could not read Secrets, exec into pods or access kube-system or nodes. No container had literal credentials in its settings. |
| Check ignore rules using synthetic paths and the quiet tracked-source check below. Inspect redacted CI secret-scan status for Git, manifests and released image layers. Review Jenkins bindings and log-masking configuration. | Sensitive files excluded. No embedded secrets or values in output. Jenkins binds its own stage credentials and does not fetch application secrets. Record missing scan coverage explicitly. | `660628-repository-checks` and `660628-secret-scan`, sec-9 | **Partly verified.** All ignore checks passed and tracked sensitive-looking files were examples or tests without real values. The indicator found no match in the build and deployment sources, the whole tree or any of the 179 commits in the repository. Of those commits, 154 were on main. On 21 December, a one-off Trivy secret scan with its default rules found nothing in the source of main or in the five released v1.0.10 images. Jenkins bound stage credentials without fetching application secrets. The pipeline still has no secret scan step. |
| Inspect released Dockerfiles, pod security contexts and the matching Trivy gate and triage record. | Minimal multi-stage images, non-root workloads, dropped capabilities and read-only root where feasible. No unapproved Critical/High finding. Exceptions have owner, expiry and control. | `660628-node-checks` and `660628-aws-checks`, sec-10 | **Pass.** All 10 containers in 9 workloads used digest-pinned images, non-root users, read-only roots, default seccomp and resource limits. All dropped every capability and disabled privileged mode and privilege escalation. Trivy passed five images for v1.0.10 (build 60, 21 Dec) with no unapproved findings or triage exceptions. The latest registry scans for all five had no findings. |

Ignore rules were checked with ten synthetic paths covering state and its backup, environment files, kubeconfig, keys, Terraform inputs, the local monitoring folder and the export spool. The quiet indicator check below covered tracked build and deployment sources. Exit code 1 means no match.

```sh
git grep -q -I -E '(AKIA|ASIA)[A-Z0-9]{16}|-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY-----' HEAD -- Jenkinsfile ':(glob)**/Dockerfile' ':(glob)deploy/kubernetes/**/*.yaml' ':(exclude,glob)**/kubeconfig*' ':(exclude,glob)**/*secret*.yaml'
```

Sources: `.gitignore:1–20,48–56`, `prod/secrets.tf:16,30,54,65`, `prod/bootstrap/node.sh.tftpl:68,135,146`, `prod/bootstrap/seatly-deployer.yaml:16–38`, `Jenkinsfile:47,65,109,137`. The image gate uses the vulnerability scanner (`infra/vagrant/jenkins/scan.py:38`).

### 7.4 Private data access

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| For each state, raw and backup bucket use s3api get-public-access-block, get-bucket-encryption, get-bucket-versioning and get-bucket-policy-status with `--bucket '<bucket>'`. Review any existing bucket policy privately, including cross-account grants. Check lifecycle configuration. | All four public blocks enabled, AES256, versioning enabled. The module declares no bucket policy or lifecycle expiry. Record NoSuchBucketPolicy distinctly from AccessDenied. Any live policy must preserve private access. | `660628-aws-checks`, sec-11 | **Pass.** All three buckets had four public access blocks, AES256, versioning and no lifecycle rule. Each policy check returned NoSuchBucketPolicy. |
| Inspect export role scope, private Volume grants for the Files API and job identity, dashboard sharing, and Silver/Gold schema metadata. Check PROD database Service types and ingress routes. | Raw S3 objects use `orders/date=YYYY-MM-DD/`. Same bytes pushed into private managed Volume. Dashboard owner-only unless manually shared, embedded credentials off. No name, email or phone in Silver/Gold. PostgreSQL and Redis are private ClusterIP services. | `660628-aws-checks`, sec-11, `660628-node-checks`, sec-12, and #660620 (18 Dec) | **Partly verified.** All 10 raw objects were under orders/date= and all PROD services were ClusterIP, including PostgreSQL and Redis. The 12 ingress paths reached only booking-service, event-service and seatly-web. On 18 Dec, Silver and Gold had no name, email or phone columns and only the owner and workspace admins shared the dashboard. Private Volume grants were not rechecked and remain unverified. |

Sources: `infra/terraform/modules/protected-bucket/main.tf:20–54`, [Daily reporting and recovery](04-technical-specification.md#daily-reporting-and-recovery), `data/export/README.md:33`, `data/databricks/README.md:15,36,52`. Inspect settings and aggregate counts only.

### 7.5 NetworkPolicies

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Compare deployed namespace policy selectors, ports and DB rules to `deploy/kubernetes/base/network-policies.yaml:4–194`. Compare monitoring rules to `ops/monitoring/kubernetes/overlays/prod/network-policies.yaml` and check connection results. | Default-deny ingress. Only booking-service reaches event-service and payment-service on 8081. Booking-service and booking-relay reach ticket-worker on 8081. PostgreSQL (5432) accepts event-service, booking-service, booking-relay, payment-service, the three migration jobs, the seed job and expire-holds. Redis (6379) accepts booking-relay and ticket-worker. Traefik reaches seatly-web, event-service and booking-service on 8080. Only the monitoring namespace exporters have the extra paths to PostgreSQL (5432) and Redis (6379). | `660628-node-checks`, sec-13 and `660628-sec-13-monitoring-policies` | **Pass.** All 11 live policies matched source (9 application, 2 monitoring). Omitting the monitoring policies from the expected list caused three node check failures. Booking-service reached PostgreSQL, event-service and payment-service, and ticket-worker reached Redis. Ticket-worker could not reach PostgreSQL or payment-service, payment-service could not reach Redis and event-service could not reach payment-service. |

The deployed policy is stricter than PLT-MH7-04 because booking-relay does not reach event-service or payment-service.

### 7.6 TLS and encryption at rest

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Review the TLS chain, trust result and current address match from an approved client. Compare issuance against last start, intermediate parameter metadata and offline root custody record. Check §6 EBS encryption and §7.4 backup bucket encryption. | Private CA chain validates for the current address after each start, intermediate in SSM, root key offline. Root disk, buckets and backups encrypted. Self-signed fallback or skipped verification leaves the TLS requirement open. | `660628-aws-checks`, sec-11 and sec-14, and `660628-node-checks`, sec-14 | **Fail.** Traefik served its default self-signed certificate with 364 days left. The private CA was absent and PLT-MH7-05 remains open. TLS 1.1 was refused and 1.2 and 1.3 were accepted. **Pass.** The root disk was encrypted and all three buckets used AES256. |

Source: [Deviations and known gaps](04-technical-specification.md#deviations-and-known-gaps).

### 7.7 Pod and host identities

| Owner read-only check | Expected result | Evidence | Result |
| --- | --- | --- | --- |
| Inspect workload identity references, host-network exceptions, CronJob specs, §6 metadata settings and timer status. Compare dated, redacted upload principal records with the expected duties. | Pods hold no AWS credentials. In-cluster jobs write local files only. Host performs boot-time parameter sync. Backup and export uploads use their own assumed roles. Verify raw and Files API handoff and timer completion before stop. | `660628-node-checks`, sec-15 | **Partly verified.** Pods passed with no AWS variables, host namespaces, host paths or mounted service account tokens. Metadata was blocked from both tested pods and returned 401 on the host without a token. Backup passed with an active timer, a successful last run, a 05:53 UTC backup and the next run due at 11:30 UTC. The reviewed manual export used owner MFA. On 22 Dec 2026, a manual start of the host service in PROD assumed the export role from the node, uploaded both copies and started the reporting run successfully. The weekday timer is active from 23 Dec. Automatic export is part of `v1.0.12`. |

The node can assume the backup role. The export role trusts the MFA operator and the node. On 22 Dec 2026, a manual start of the host service in PROD assumed the export role from the node, uploaded both copies and started the reporting run successfully. The weekday timer is active from 23 Dec. Automatic export is part of `v1.0.12`. Sources: [export role trust](../infra/terraform/prod/iam.tf), `prod/backup.tf:12–23`, `prod/bootstrap/node.sh.tftpl:118,148`, [PROD baseline](04-technical-specification.md#prod-baseline-as-implemented-w2).

## 8. Reviewed risk list

The list was reviewed on 21 December and the estimates are qualitative.

| Risk and source | Likelihood | Impact | Mitigation or review action | Owner | Status |
| --- | --- | --- | --- | --- | --- |
| Default certificate and skipped trust check ([Deviations and known gaps](04-technical-specification.md#deviations-and-known-gaps)) | High | High | Verify private CA issuance and trust after start. Keep open until evidenced. | Owner | Reviewed 21 Dec. Open and accepted for Checkpoint 4. Traffic is encrypted, but the two allowed clients cannot verify the server without the private CA. Disclosed in the release declaration, Known issues (#660629). |
| Long-lived CI key can run commands as root ([Deviations and known gaps](04-technical-specification.md#deviations-and-known-gaps)) | Medium | High | Check one-node/document scope, audit trail, 90-day rotation and deactivation outside releases. | Owner | Reviewed 21 Dec. Open with reduced scope. The 10-day-old key has no console login and can run root commands through one document on one instance. Planned: deactivate it on 24 December after final release checks and remove it at teardown. |
| Missing scheduled export or wrong upload identity ([Deviations and known gaps](04-technical-specification.md#deviations-and-known-gaps), `prod/iam.tf:122`) | High | High | Check timer history, trust and successful handoff before evening stop. | Owner | Reviewed 21 Dec. Open. Manual export in `v1.0.11` used MFA. On 22 Dec 2026, a manual start of the host service in PROD assumed the export role from the node, uploaded both copies and started the reporting run successfully. The weekday timer is active from 23 Dec. Automatic export is part of `v1.0.12`. The owner checks source totals on manual runs. Disclosed in the release declaration, Known issues (#660629). |
| Running pods retain credentials after rotation ([Deviations and known gaps](04-technical-specification.md#deviations-and-known-gaps)) | Medium | High | Review sync and workload restart evidence for the latest rotation. | Owner | Reviewed 21 Dec. Accepted. No parameter has changed since creation 11 days ago, so no pod holds an old value. Sync Secrets and restart workloads after rotation. |
| Surplus CPU credits or retained versions increase spend (`prod/alerts.tf:64`, `docs/03-project-plan.md:75`) | Medium | Medium | Review the credit alarm, noncurrent storage and billed usage. Reprice the projection. | Owner | Reviewed 21 Dec. Low now with no surplus charge and the credit alarm OK. The 55 older state versions used 1.68 MB and S3 cost was under USD 0.01. Track backup retention without expiry in #660624. |
| Billing lag understates recent usage (`docs/03-project-plan.md:75`) | Medium | Medium | Record latest billed day and reconcile again at the next dated check. | Owner | Reviewed 21 Dec. Accepted. All 21 days are estimated and the latest billed day, 20 Dec, is partial. Check again before 24 December. |
| Long-lived alert publisher key (`prod/alerts.tf:81,92`) | Low | Low | Limit publishing to one topic. | Owner | Reviewed 21 Dec. The 5-day-old key remains active with one-topic scope. Planned: deactivate it when PROD monitoring ends on 29 December and remove it at teardown. |
| No pipeline secret scan (`infra/vagrant/jenkins/scan.py:38`) | Low | High | Run the one-off scan again for the final release. | Owner | Reviewed 21 Dec. Open. The one-off secret scan on 21 December found nothing in the source of main or in the five released images. No commit had an indicator match. The pipeline does not repeat the scan. Add a pipeline secret scan. Disclosed in the release declaration, Known issues (#660629). |

## 9. Evidence and masking for #660628

The `sec-<n>` numbers in §7 are labels inside the named check files. Show the date, region, period, units, filter key, control and result. Preserve only role duties and decisions for identities. Crop headers and filter chips containing identities. Mask account and resource IDs, ARNs, tag values, principal and resource names, email, endpoints, addresses and client CIDRs. Exclude raw rows, credentials, parameter values, key material, state, environment files and kubeconfigs. Inspect the rendered attachment before uploading. See NFR-SEC-01 in §2.

| D15-02 completion item | Ticket evidence, 21 Dec |
| --- | --- |
| Redacted access checks | §7 results in `660628-aws-checks`, `660628-policy-checks`, `660628-node-checks`, `660628-repository-checks` and `660628-secret-scan`, with the policy comparison in `660628-sec-13-monitoring-policies` |
| Dated attributable spend | `660628-cost-2026-12-21-daily` shows the period, daily totals, service totals and total. §5 records the billing lag. |
| Monthly projection reconciled to usage | §3 inventory, §6 actual usage and differences, §4 recalculation and §5 variance |
| Reviewed risk list | §8 lists eight reviewed risks, their owners, residual risks and follow-ups |
