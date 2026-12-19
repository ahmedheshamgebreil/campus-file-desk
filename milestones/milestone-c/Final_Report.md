# Campus File Desk — Milestone C Final Report

**Course:** CSE363 Cloud Computing  **Region:** us-east-1 (AWS Academy Learner Lab)  **Team:** see section 9

## 1. Scope and how to read the evidence

Campus File Desk lets a user create a campus service request, retrieve it, change its status and attach documents. This package contains the application
source, Docker/Compose deployment, AWS bootstrap and evidence scripts, the architecture diagram, four decision records (D1–D4), the IAM matrix, the cost
estimate, the test matrix and the evidence files.

Every result is labelled with how it was obtained:

* **measured** – command output saved in `evidence/` (script output is timestamped and account-id-redacted);
* **recorded** – read from the AWS Console / CloudShell by a team member and written down in `evidence/*.txt` (no screenshot is invented);
* **estimated** – a list-price calculation, not a bill;
* **not run** – a script is provided (`scripts/run_all_evidence.sh`, `RUN_EVIDENCE.md`, `scripts/security_probe_external.sh`) but was not executed or its output is not attached; such a row is never reported as passed.

## 2. Architecture

![architecture](docs/architecture.png)

Two Compose services run on one Amazon Linux EC2 instance in a custom VPC `10.20.0.0/16`: `app` (FastAPI, uid 10001, port 8000) and `db` (PostgreSQL 16,
reachable only by service name on the private Compose network). The public subnet `10.20.1.0/24` routes `0.0.0.0/0` to the Internet Gateway; the private subnet
`10.20.2.0/24` has no IGW route and there is no NAT Gateway. PostgreSQL files and local attachments live on a separate **gp3 EBS volume** mounted at
`/mnt/campusdesk-data` (XFS). In S3 mode attachments go to a **private, versioned S3 bucket** through the instance's role (`LabInstanceProfile`/`LabRole`; no
access keys), and downloads are short-lived presigned URLs. Design rationale: `docs/decisions/D1`–`D4`.

## 3. Application and deployment

| Area | What is implemented |
|---|---|
| API | `GET /health` (503 when the database is unreachable), `GET/POST /api/requests`, `GET /api/requests/{id}`, `PATCH /api/requests/{id}/status`, `POST/GET /api/requests/{id}/attachments`, `GET /api/attachments/{id}/download` |
| Validation | field lengths, e-mail format, status whitelist (400), UUID path parameters, upload limit `MAX_UPLOAD_MB` (default 10 MB → 413) |
| Web UI | one page; user text is inserted with `textContent` only (no `innerHTML`), guarded by a unit test and a `node --check` syntax test |
| Container | multi-stage `python:3.12-slim`, dependency-layer caching, non-root fixed uid/gid 10001, `HEALTHCHECK`; baseline `Dockerfile.singlestage` kept for the D3 comparison |
| Compose | `db` health check, `app` waits for it (`service_healthy`), `restart: unless-stopped`, only 8000 published |
| Bootstrap | `scripts/campusdesk_user_data.sh`: installs Docker/Compose, finds the non-root EBS device, formats and mounts it, `chown`s uploads to uid 10001, generates the DB password at run time (nothing embedded) |
| Unit tests | `pytest -q` in `source/phaseb_complete` – **6 passed** (validation, serialization, status set, no-`innerHTML` guard, page JavaScript syntax) |

## 4. Verification matrix (T1–T8, detail in `docs/test_matrix.md`)

| ID | Requirement | Evidence | Status |
|---|---|---|---|
| T1 | Reachability and workflow on EC2 | `evidence/ec2_live_verification.txt`, `aws_evidence_notes.txt` | **Recorded:** UI 200, create 201 (`31c68388-…`), retrieve 200, PATCH → `in_progress`, attachment 201 (local mode) |
| T2 | Container cooperation, status/logs/health | `evidence/ops_snapshot_20261219T171124Z.txt` | **Measured – PASS:** app and db Up/healthy, app→db query `(1,)`, runtime `uid=10001`, `/health` 200, db `5432/tcp` with no host binding and no host listener on 5432 |
| T3 | Persistence across recreation | `evidence/persistence_test_20261219T171152Z.txt` | **Measured – PASS:** record and attachment survived `docker compose down` + `up -d` (new container ids). EC2 stop/start variant not run |
| T4 | S3 versioning and controlled access | `evidence/s3_demo_20261219T171137Z.txt`, `s3_operational_evidence.txt` | **Measured – PASS:** Block Public Access on, versioning on, two versions of one key, prior version retrievable, presigned URL 200, unsigned 403, expired 403 |
| T5 | EBS snapshot and restore | `evidence/ebs_restore_verify_20261219T171214Z.txt`, `ebs_snapshot_evidence.txt` | **Measured – PASS:** snapshot `snap-031563f060cc035d1` (47 s), volume `vol-0303135fa453d7b76` restored and mounted read-only, marker file identical, restored volume deleted. Earlier Console-recorded snapshot `snap-057192d996b1b5595` also Completed |
| T6 | Security: 1 allowed + 2 blocked paths, IAM allow/deny | `evidence/iam_denial_test_20261219T171130Z.txt`, `cli_evidence_…` (NET-5), `security_probe_actual.txt` | IAM **Measured – PASS** (S3 and EC2 read allowed; `iam:CreateUser`, `iam:CreateRole`, Organizations denied). Allowed path measured (HTTP 200). No 5432 rule. The first `cli_evidence` run showed TCP 22 open to `0.0.0.0/0`; it was then restricted to the administrator's single address (confirmed in the two later runs). **Not done:** the independent external probe (`scripts/security_probe_external.sh`) was not run, so the blocked-port result rests on configuration evidence |
| T7 | CLI automation | `evidence/cli_evidence_20261219T171112Z.txt` | **Measured – PASS:** 17 read-only calls over EC2, EBS, VPC and S3, all exit 0 (`t3.micro`, IMDSv2 `required`, no NAT, no Elastic IP) |
| R6 | Image quality comparison (D3) | `evidence/image_compare_20261219T172934Z.txt` | **Measured:** size 1.26 GB → 266 MB, cold build 41 s → 22 s, code-only rebuild 17 s → 1 s, runtime user root → uid 10001 |
| T8 | Operational failure and recovery | `evidence/failure_scenario_20261219T174303Z.txt`, incident I-1 | **Measured – PASS:** F1 app stopped → recovered in 2–3 s; F2 app process killed → restart policy recovered it in ~3 s (`RestartCount=1`); F3 db stopped → `/health` 503, back to 200 within 1 s of the db restart. Finding: `docker compose kill` disables the restart policy (the app stayed down in an earlier run), so a crash is simulated by killing the process |

## 5. Incident I-1 (real, 2026-12-17)

The first attachment upload returned HTTP 500. Cause (recorded in `evidence/aws_evidence_notes.txt`): the bind-mounted EBS uploads directory did not belong to the non-root user the container runs as (uid 10001). Fix: the EBS uploads directory was given to the container user (the bootstrap script now does this); the retry returned 201
(`evidence/ec2_live_verification.txt`). Lesson: a non-root container needs the host path prepared with the same fixed uid.

## 6. Verified AWS resources (recorded; `evidence/aws_resources_recorded.md`)

VPC `vpc-06acc527a52d88f8d`; public subnet `subnet-0bfc23089d5cd3c78`; private subnet `subnet-0cba74609fa3890fa`; Internet Gateway `igw-0979650e3d59e3c43`; security group
`sg-0bf3b513046b9a204`; instance `i-032dd89cffb60c810`; data volume `vol-004ba1d0d7274eafb` (gp3, 8 GiB, `us-east-1a`); snapshot `snap-057192d996b1b5595`; bucket
`campus-file-desk-816832106194-20261217`. The public IPv4 changes after every Learner Lab stop/start.

## 7. Security, IAM and cost

* **No secrets in the package:** the DB password is generated on the instance, `.env` is git-ignored, `scripts/check_placeholders.sh` also scans for key patterns.
* **Network:** PostgreSQL has two independent barriers (no host port, no security-group rule). The security group allows TCP 8000 (application) and 80/443 (the separate bonus HTTPS endpoint) from anywhere. Port 22 was found open to `0.0.0.0/0` in the first measurement on 2026-12-19 and was restricted to the administrator's single address, confirmed by two later runs. The app endpoint is plain HTTP in this MVP (limitation).
* **IAM:** the Learner Lab does not allow creating IAM users, roles or policies, so the pre-provisioned `LabRole` is used through the instance profile. `docs/iam_matrix.md` lists
  what the app and operators need, the least-privilege policy we would attach where IAM creation is allowed, and why a role beats access keys. Observed results (measured): all required S3/EC2/EBS actions allowed; IAM user/role creation and Organizations denied. `LabRole` also carries EKS, ECR and SSM policies the project does not use.
* **IMDSv2 and instance type:** measured by `cli_evidence.sh` (EC2-1): `t3.micro`, `HttpTokens=required`, instance profile `LabInstanceProfile`.
* **Cost:** `docs/cost_estimate.md` is an **estimate** (about $1.90 for the lab scenario, about $12.5 if the instance is left running a month, t3.micro assumed). The design avoids NAT Gateway, load balancer and Kubernetes.
  Unit prices still need to be confirmed in the AWS Pricing Calculator. The cleanup checklist and `scripts/teardown.sh` (dry-run first) remove EC2, EBS, snapshots, S3 versions and delete markers.

## 8. Limitations and future work

Single instance (no high availability); HTTP only; no authentication in the core application; S3 presigned URLs created with lab credentials expire when the lab session ends; no vulnerability scan of the image; the
independent external blocked-port probe was not run (the script is included), so closed ports are shown by configuration only (section 4 and `docs/test_matrix.md`).

## 9. Contributions

| Member | Student ID | Lead area | Evidence |
|---|---:|---|---|
| Khaled Mahmoud Aly | 23101563 | Solution architect / research | architecture diagram, D1–D4 |
| Ahmed Mohamed Ali | 23101550 | AWS compute and networking | VPC, EC2, security group |
| Ahmed Hesham Gebreil | 23100763 | Identity and storage | IAM matrix, EBS snapshot/restore, S3 versioning |
| Ahmed Mohamed Ibrahem | 23101548 | Docker and deployment | Dockerfile, Compose, bootstrap |
| Mostafa Ahmed Ezzat | 23100850 | Automation and cost | CLI scripts, cost estimate, teardown |
| Abdullah Mohamed Shaheen | 21100849 | Testing and documentation | tests, test matrix, README |

Details per member: `docs/contribution_log.md`.

## 10. AI-assistance declaration

AI assistance was used to organize documentation, review scripts and find consistency and security issues. All cloud measurements come from the authorized AWS environment and are kept as recorded output;
generated text is not used as evidence.
