# Campus File Desk — Milestone C Final Submission Report

**Course:** CSE363 Cloud Computing  
**Application:** Campus File Desk  
**Region:** us-east-1

## 1. Submission scope

This package contains the source code, Docker/Compose deployment, AWS bootstrap and evidence scripts, architecture source and PNG, and the verification report. Cloud results are labelled as measured only when backed by saved output or a recorded AWS Console confirmation; no screenshot or result is invented.

## 2. Architecture

The application runs as FastAPI and PostgreSQL Compose services on one Linux EC2 instance in a custom VPC. The public subnet has the Internet Gateway route required for the demonstration endpoint. The private subnet has no Internet Gateway route. The intended design keeps PostgreSQL on the Compose network without host port publication. AWS Console review showed one inbound permission entry for the security group and no PostgreSQL ingress in the visible summary. The sandbox TCP path accepted even an unused control port, so its raw connect results are not treated as valid external reachability evidence. Attachments can use an EBS-backed local directory or the private versioned S3 bucket through the EC2 instance role. See `source/phaseb_complete/phase-a/architecture.mmd` and `architecture.png`.

## 3. Application and deployment

The API supports request creation, retrieval, status updates and attachments. `STORAGE_MODE=local` uses the mounted EBS data directory. `STORAGE_MODE=s3` uses boto3 with the EC2 role, S3 versioning and a short-lived presigned download URL. The bootstrap script has no embedded password; it generates a runtime database password and discovers the non-root EBS device by excluding the root disk.

## 4. Verification matrix

| Requirement | Evidence | Status |
|---|---|---|
| Local Compose startup and health | `evidence/ec2_live_verification.txt` and `scripts/capture_local_evidence.sh` | Live EC2 Compose evidence completed; repeatable local capture script included |
| CRUD vertical slice | `evidence/ec2_live_verification.txt` | Completed: create, retrieve and status update were measured |
| Attachment upload | `evidence/ec2_live_verification.txt` | Completed in local/EBS mode after correcting uploads-directory ownership |
| Persistence after recreation | Existing deployment notes and capture script | Previously measured in the deployment session; rerun script before Canvas upload if instructor requires raw output |
| Non-root runtime and image size | `scripts/capture_local_evidence.sh` | Capture script included; raw output should be generated on a Docker-enabled host |
| EC2/VPC configuration | `evidence/aws_configuration.txt` | Completed from authorized Learner Lab configuration |
| S3 bucket and controlled storage configuration | `evidence/s3_operational_evidence.txt` | Completed: bucket creation, Versioning Enabled, SSE-S3 and bucket-owner enforced were verified in Console |
| S3 object upload and multiple-version demonstration | `evidence/s3_operational_evidence.txt` | Completed: same object key uploaded twice in authenticated CloudShell; two distinct S3 versions were returned |
| EBS snapshot creation | `evidence/ebs_snapshot_evidence.txt` | Completed: snapshot `snap-057192d996b1b5595` reached Completed, 100% |
| EBS snapshot completion and restore | `evidence/ebs_snapshot_evidence.txt` | Completed: temporary volume `vol-08927cdc454c01e69` was created Available from the snapshot and then deleted |
| Allowed application path | `evidence/security_probe_actual.txt` | Completed: local health HTTP 200 and public application HTTP 200 were measured |
| External blocked-port probes | `evidence/security_probe_actual.txt` | AWS Console configuration supports the intended restriction; sandbox TCP interception invalidated raw connect results, so an independent external probe is still required |
| Failure and recovery | `scripts/ebs_recovery.sh` and `evidence/ebs_snapshot_evidence.txt` | Snapshot restore and cleanup completed; script remains reproducible |

## 5. Verified AWS resources

The authorized Learner Lab account was `816832106194` in `us-east-1`. The measured environment included VPC `vpc-06acc527a52d88f8d` (`10.20.0.0/16`), public subnet `subnet-0bfc23089d5cd3c78` (`10.20.1.0/24`), private subnet `subnet-0cba74609fa3890fa` (`10.20.2.0/24`), Internet Gateway `igw-0979650e3d59e3c43`, instance `i-032dd89cffb60c810`, and EBS data volume `vol-004ba1d0d7274eafb` (gp3, 8 GiB). The S3 bucket was `campus-file-desk-816832106194-20261217`; its ARN and configuration are saved in `evidence/aws_configuration.txt`. The EBS snapshot submission was confirmed as `snap-057192d996b1b5595`.

## 6. Security and cost

No password or private key is committed. The application runs as a non-root user, IMDSv2 was required in the documented configuration, and the design avoids NAT Gateway, load balancer and Kubernetes. AWS Console review shows the intended restricted inbound configuration; an independent external network probe remains required because the sandbox TCP path intercepts connections. Delete EC2, EBS, snapshots, S3 objects/versions and other retained resources after evidence collection unless the instructor requires them to remain.

## 7. Contributions

| Member | Student ID | Lead area | Contribution evidence |
|---|---:|---|---|
| Khaled Mahmoud Aly | 23101563 | Solution architect/researcher | Architecture and report |
| Ahmed Mohamed Ali | 23101550 | AWS compute/networking | EC2/VPC evidence |
| Ahmed Hesham Gebreil | 23100763 | Identity/storage | IAM, EBS and S3 evidence |
| Ahmed Mohamed Ibrahem | 23101548 | Docker/deployment | Dockerfile, Compose and bootstrap |
| Mostafa Ahmed Ezzat | 23100850 | Automation/cost | Scripts, cost and cleanup |
| Abdullah Mohamed Shaheen | 21100849 | Testing/documentation | Tests and final documentation |

## 8. AI-assistance declaration

AI assistance was used to organize documentation, review scripts and identify consistency and security issues. All cloud measurements in this package come from the authorized AWS environment and are retained as recorded output or Console confirmations; generated text is not a substitute for operational evidence.

## 9. Final submission checklist

Before uploading to Canvas, run the included evidence scripts on a Docker/AWS-enabled environment if the instructor requires raw command transcripts, review the archive for secrets, and complete the AWS cleanup checklist. The package records the S3 object upload and multiple-version demonstration as completed using authenticated CloudShell output. EBS snapshot completion, restore, and cleanup were verified and recorded.
