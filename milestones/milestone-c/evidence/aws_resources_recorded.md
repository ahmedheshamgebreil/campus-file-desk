# AWS resources recorded from the authorized Learner Lab (us-east-1)

Source: values recorded by the team during console/CloudShell review on 2026-12-17/18 (see `aws_evidence_notes.txt`,
`ebs_snapshot_evidence.txt`, `s3_operational_evidence.txt`, `security_probe_actual.txt`). These are **recorded values**, not a CLI dump.
For machine-generated proof, run `scripts/cli_evidence.sh` and keep its output beside this file.

| Resource | Identifier | Detail |
|---|---|---|
| VPC | `vpc-06acc527a52d88f8d` | `10.20.0.0/16` |
| Public subnet | `subnet-0bfc23089d5cd3c78` | `10.20.1.0/24`, route `0.0.0.0/0 -> IGW` |
| Private subnet | `subnet-0cba74609fa3890fa` | `10.20.2.0/24`, no IGW route, no NAT |
| Internet Gateway | `igw-0979650e3d59e3c43` | attached to the VPC |
| Security group | `sg-0bf3b513046b9a204` (`campus-file-desk-sg`) | measured (NET-5): on 2026-12-19 17:11 UTC inbound TCP 8000, 80, 443 and 22 were all from `0.0.0.0/0`; after the fix (`cli_evidence_20261219T172347Z.txt`, `..T173639Z.txt`) port 22 is allowed only from the administrator's single address (`/32`), 8000/80/443 stay public; no PostgreSQL rule. 80/443 serve the bonus HTTPS endpoint |
| EC2 instance | `i-032dd89cffb60c810` | `t3.micro`, AMI `ami-0b371e9137cb26847`, IMDSv2 `required`, profile `LabInstanceProfile` (measured: `cli_evidence_20261219T171112Z.txt`, EC2-1) |
| EBS data volume | `vol-004ba1d0d7274eafb` | gp3, 8 GiB, us-east-1a, `/dev/sdf` (= `/dev/nvme1n1`), mounted `/mnt/campusdesk-data` (XFS) |
| EBS snapshot | `snap-057192d996b1b5595` | Completed 100%, 118.5 MiB, not encrypted |
| Restored test volume | `vol-08927cdc454c01e69` | created Available from the snapshot, then deleted |
| S3 bucket | `campus-file-desk-816832106194-20261217` | Versioning Enabled, SSE-S3, bucket-owner enforced; 2 versions of `evidence/demo.txt` |

Public IPv4 changes after each EC2 stop/start; record the current one when testing.
