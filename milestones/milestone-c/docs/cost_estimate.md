# Cost estimate and hidden charges (R8)

**Region / pricing basis:** us-east-1, On-Demand, Linux. **Status of numbers: ESTIMATED.** Unit prices below are the public list prices
as recalled by the team's tooling and **must be re-checked in the AWS Pricing Calculator before submission** (Billing/Cost Explorer are
restricted in the Learner Lab). The unit prices were **not** re-checked in the Pricing Calculator for this submission, so every total below stays an estimate.

Instance type: `t3.micro` - **measured** (`evidence/cli_evidence_20261219T171112Z.txt`, EC2-1), so the compute figures below use the right price.

## Scenario A - project as run in the lab (40 instance-hours, one month of storage)

| Resource | Quantity (assumption / measured) | Unit price (estimated) | Monthly cost |
|---|---|---|---|
| EC2 `t3.micro` runtime | 40 h (about ten 4-hour sessions) - assumption | $0.0104 / h | $0.42 |
| Public IPv4 address (in use) | 40 h - assumption | $0.005 / h | $0.20 |
| EBS gp3 root volume | 8 GiB - assumption | $0.08 / GiB-month | $0.64 |
| EBS gp3 data volume | 8 GiB - **measured** (`vol-004ba1d0d7274eafb`) | $0.08 / GiB-month | $0.64 |
| EBS snapshot | 118.5 MiB full size - **measured** (`snap-057192d996b1b5595`) | $0.05 / GiB-month | $0.01 |
| S3 Standard storage + versions | < 1 MB - **measured** (2 versions of a 39-byte object, plus test files) | $0.023 / GB-month | < $0.01 |
| S3 requests | about 100 PUT/GET - assumption | $0.005 / 1,000 PUT | < $0.01 |
| Data transfer out | < 1 GB - assumption | first 100 GB/month free (aggregate) | $0.00 |
| NAT Gateway / load balancer / Elastic IP | **none** - design decision | - | $0.00 |
| **Total** | | | **about $1.90** |

## Scenario B - instance accidentally left running for a month (730 h)

| Resource | Cost |
|---|---|
| EC2 `t3.micro` 730 h | $7.59 |
| Public IPv4 730 h | $3.65 |
| EBS 16 GiB gp3 | $1.28 |
| Snapshot | $0.01 |
| **Total** | **about $12.53** |

The Learner Lab stops instances when a session ends, but EBS volumes, snapshots and S3 data continue to accrue charges, and Learner Lab credit is finite - the team tracks the credit shown on the lab dashboard (dashboard on 2026-12-19: **$0.2 used of $50**; the starting balance was not recorded).

## Potential hidden charges

| Item | Why it can surprise | Mitigation |
|---|---|---|
| Public IPv4 | charged hourly while allocated, including on a running instance | stop/terminate when idle; no Elastic IP without approval |
| Idle Elastic IP | charged while **not** associated | none created (`NET-7` in cli_evidence); release in teardown |
| EBS on stopped instance | volumes bill until deleted | delete volumes in teardown |
| Snapshots | incremental storage accumulates | delete after evidence (`teardown.sh`) |
| S3 versions / delete markers | old versions keep billing after "deleting" an object | teardown empties **all versions** then the bucket |
| Data transfer | cross-AZ / internet egress | single AZ, small payloads |
| Restored test volumes | forgotten after restore tests | `ebs_restore_verify.sh` deletes them in a trap |

## Tested cleanup checklist

Run `./scripts/teardown.sh` (dry-run) -> review -> `CONFIRM=yes ...` **only after evidence is committed**. Order and verification:

- [ ] Evidence collected and committed (`scripts/check_placeholders.sh` passes)
- [ ] EC2 instance terminated
- [ ] Data/root volumes and restore-test volumes deleted (`describe-volumes` empty)
- [ ] Snapshots deleted (`describe-snapshots --owner-ids self` empty)
- [ ] S3 bucket emptied (all versions + delete markers) and deleted
- [ ] Elastic IPs: none / released
- [ ] Optional: custom VPC, subnets, route tables, IGW, security group removed (free, but tidy)
- [ ] Dry-run of `teardown.sh` shows nothing left - saved as `evidence/teardown_<UTC>.txt`. **Not done yet by design:** the resources are kept until grading is finished; the dry-run (`evidence/teardown_20261219T171347Z.txt`) lists what exists today, including snapshot `snap-031563f060cc035d1`, which must be removed too.
