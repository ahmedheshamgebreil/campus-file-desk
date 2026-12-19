# Test matrix (T1-T8)

Each row records goal, steps, expected output, actual result, outcome, date and evidence reference (section 8 of the assignment).
**PASS** = evidence exists in `evidence/`. **PENDING** = a script is provided; run it, paste the actual result and flip the status.
Placeholders `⟦FILL⟧` are blocked by `scripts/check_placeholders.sh`.

| ID | Goal | Steps / input | Expected | Actual result | Outcome | Date | Evidence |
|---|---|---|---|---|---|---|---|
| T1 Reachability | User reaches the deployed EC2 app and completes a workflow | open `http://<ip>:8000/`; create request; list; change status | HTTP 200 UI; 201 on create; record listed; status `in_progress` | UI HTTP 200; create 201 (`31c68388-...`); retrieve 200; PATCH -> `in_progress` | **PASS** | 2026-12-17/18 | `evidence/ec2_live_verification.txt`, `evidence/security_probe_actual.txt` |
| T2 Container cooperation | Two Compose services communicate; status, logs, health | `scripts/ops_snapshot.sh` | both `healthy`; app->db query returns `(1,)`; only 8000 published | compose ps showed app+db Up/healthy; db 5432 not host-bound (recorded). Raw run: ⟦FILL: result of ops_snapshot.sh⟧ | PENDING (partial evidence) | ⟦FILL⟧ | `evidence/ops_snapshot_*.txt` |
| T3 Persistence | Saved record + file survive container recreation | `scripts/persistence_test.sh` (and `verify` after EC2 stop/start) | record and attachment content identical after `down`/`up` | Previously recorded: record survived `up -d --force-recreate`. Scripted run: ⟦FILL⟧ | PENDING (partial evidence) | ⟦FILL⟧ | `evidence/persistence_test_*.txt` |
| T4 Storage protection | S3 version history + controlled access | `BUCKET=... scripts/s3_demo.sh` | 2 versions; old version retrievable; presigned 200; unsigned 403; expired 403 | 2 versions observed (`r0bZA4...`, `9534bf...`) in CloudShell. Presigned/unsigned/expired: ⟦FILL⟧ | PENDING (versions PASS) | ⟦FILL⟧ | `evidence/s3_operational_evidence.txt`, `evidence/s3_demo_*.txt` |
| T5 Recovery | EBS snapshot + restore with sample file | `scripts/ebs_restore_verify.sh` | marker file present, identical, on restored volume | snapshot `snap-057192d9...` Completed 100%; volume `vol-08927cdc...` Available, then deleted. Marker check: ⟦FILL⟧ | PENDING (restore PASS, sample-file check outstanding) | ⟦FILL⟧ | `evidence/ebs_snapshot_evidence.txt`, `evidence/ebs_restore_verify_*.txt` |
| T6 Security | 1 allowed + 2 blocked paths; IAM allow/deny | `scripts/security_probe_external.sh <ip>` from an outside network; `scripts/iam_denial_test.sh` on EC2 | A1 200; B1 5432 blocked; B2 SSH blocked; `iam:CreateUser` AccessDenied | Allowed path measured (HTTP 200). Sandbox probe invalid (control port connected). External: ⟦FILL⟧ IAM: ⟦FILL⟧ | PENDING | ⟦FILL⟧ | `evidence/security_probe_external_*.txt`, `evidence/iam_denial_test_*.txt` |
| T7 Automation | CLI commands + reusable script | `scripts/cli_evidence.sh` | EC2/EBS/VPC/S3 details printed, exit codes recorded | ⟦FILL⟧ | PENDING | ⟦FILL⟧ | `evidence/cli_evidence_*.txt` |
| T8 Operational failure | Diagnose stopped/unhealthy container, recover | `scripts/failure_scenario.sh` | F1/F2/F3 recover; times recorded | Real incident I-1 (HTTP 500 on first upload) diagnosed and fixed 2026-12-17. Scripted F1-F3: ⟦FILL⟧ | PENDING (incident documented) | ⟦FILL⟧ | `evidence/failure_scenario_*.txt`, `evidence/aws_evidence_notes.txt` |

## Application unit tests (offline)

`cd source/phaseb_complete && pip install -r requirements-dev.txt && pytest -q` - validation, serialization, status set, and a guard that the UI never uses `innerHTML`. Result: ⟦FILL: paste `pytest -q` output⟧
