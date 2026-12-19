# Campus File Desk

A containerized campus request and document workspace deployed on AWS (EC2 + VPC + IAM role + EBS + S3 + Docker Compose).
Users create service requests, retrieve them, update their status and attach documents (EBS-backed local mode or private versioned S3 with presigned URLs).

| Document | Purpose |
|---|---|
| `Final_Report.md` | technical report (milestone C) |
| `docs/architecture.svg` / `.png` | architecture diagram |
| `docs/decisions/` | four research/trade-off records (D1-D4) |
| `docs/iam_matrix.md`, `docs/cost_estimate.md`, `docs/test_matrix.md`, `docs/contribution_log.md` | R3, R8, section 8 tests, contributions |
| `evidence/` | recorded and script-generated evidence (see `evidence/README.md`) |
| `RUN_EVIDENCE.md` | the ordered commands that produce the remaining evidence files |

## Repository layout
```
source/phaseb_complete/   application, Dockerfile(s), compose.yaml, .env.example, tests/
scripts/                  AWS/ops/evidence scripts (all documented in their headers)
docs/  evidence/          documentation and evidence
```

## 1. Prerequisites
- Local: Docker + Docker Compose v2, `curl`, Python 3.12 (only for unit tests).
- AWS: AWS Academy Learner Lab (us-east-1), `LabInstanceProfile` attachable to EC2, AWS CLI v2 (CloudShell has it). **Never** commit lab credentials.

## 2. Local startup
```bash
cd source/phaseb_complete
cp .env.example .env              # set a strong POSTGRES_PASSWORD and keep DATABASE_URL consistent
docker compose config
docker compose up --build -d
./scripts/local_smoke.sh          # create + retrieve vertical slice
./phase_b_check.sh                # create, recreate containers, verify persistence
```
Open http://127.0.0.1:8000/ . API docs: http://127.0.0.1:8000/docs . Storage mode is `local` by default (`./data/uploads`).

## 3. Tests
```bash
cd source/phaseb_complete
pip install -r requirements-dev.txt && pytest -q          # offline unit tests
../../scripts/persistence_test.sh                         # T3 (needs the stack running)
../../scripts/image_compare.sh                            # R6 measured comparison
```
End-to-end tests T1-T8 and their evidence files are listed in `docs/test_matrix.md`.

## 4. AWS deployment (summary; details in the report)
1. **Network (once):** VPC `10.20.0.0/16`; public subnet `10.20.1.0/24` with route `0.0.0.0/0 -> Internet Gateway`; private subnet `10.20.2.0/24` with **no** IGW route; no NAT Gateway.
2. **Security group:** inbound TCP 8000 for the application; administrative access only from the authorized administrator source; **no rule for 5432**.
3. **EC2:** Amazon Linux 2023 in the public subnet; attach **LabInstanceProfile**; require IMDSv2; add a second **gp3 EBS volume** in the same AZ (e.g. 8 GiB as `/dev/sdf`).
4. **Deploy:** from the repo root `cd source && zip -r ../campusdesk.zip phaseb_complete`, copy it to the instance as `/opt/campusdesk.zip` (scp / `aws s3 cp`), then `sudo bash scripts/campusdesk_user_data.sh` (installs Docker/Compose, formats+mounts the EBS volume at `/mnt/campusdesk-data`, generates a random DB password, starts the stack). The same script can be used as EC2 user-data once the archive is reachable.
5. **S3 mode (optional):** create a private bucket (Block Public Access ON, versioning ON); in `/opt/campus-file-desk/.env` set `STORAGE_MODE=s3`, `S3_BUCKET=<bucket>`; `docker compose up -d`. Credentials come from the instance profile.
6. **Verify:** `curl http://<public-ip>:8000/health` -> `{"status":"ok",...}`. The public IP changes after every stop/start.

### Persistence across EC2 stop/start
`persistence_test.sh` (creates a record + file, recreates containers, verifies) -> stop and start the instance in the console -> note the **new** public IP -> `docker compose ps` (restart policy brings services back) -> `persistence_test.sh verify`.

## 5. Evidence collection
See `RUN_EVIDENCE.md` for the ordered command list (`scripts/run_all_evidence.sh` runs the EC2 part in one go). All scripts write timestamped files to `evidence/`, redact AWS account ids, and never print credentials.

## 6. Troubleshooting
| Symptom | Likely cause | Check / fix |
|---|---|---|
| `POST .../attachments` returns 500 | uploads directory not writable by uid 10001 | `ls -ld /mnt/campusdesk-data/uploads`; `sudo chown -R 10001:10001 ...`; `docker compose logs app` (incident I-1) |
| `docker compose up` fails: `Set POSTGRES_PASSWORD` | missing `.env` | `cp .env.example .env` |
| `/health` returns 503 | database not reachable/healthy | `docker compose ps`, `docker compose logs db` |
| Bootstrap: "No non-root EBS block device" | volume not attached yet | attach in the console; `lsblk` (Nitro shows `/dev/nvme1n1`, not `/dev/sdf`) |
| Browser cannot open the app after restart | public IP changed | read the new IP from the console |
| Presigned URL says AccessDenied/Expired | lab credentials expired or TTL over | log in again; regenerate shortly before the demo |
| `s3_demo.sh`/CLI: `ExpiredToken` | lab session ended | restart the lab, refresh temporary credentials |

## 7. Teardown
```bash
BUCKET=... INSTANCE_ID=... VOLUME_IDS="vol-..." SNAPSHOT_IDS="snap-..." ./scripts/teardown.sh          # dry run
CONFIRM=yes BUCKET=... INSTANCE_ID=... VOLUME_IDS="..." SNAPSHOT_IDS="..." ./scripts/teardown.sh      # only after evidence is committed
```
Cleanup checklist: `docs/cost_estimate.md`. Locally: `docker compose down` (add `-v` only if you want to delete named volumes; data is bind-mounted under `./data`).

## 8. Security notes
No secrets in the repository (`scripts/check_placeholders.sh` scans for key patterns); `.env` is git-ignored and created at deploy time with a random password; the app runs non-root; PostgreSQL has no published port; S3 Block Public Access stays on; synthetic data only.
