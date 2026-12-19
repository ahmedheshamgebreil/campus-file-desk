# Evidence index

Only real command output or recorded console confirmations belong here - never passwords, private keys, signed URLs or invented results.
Scripts write timestamped files (`<name>_<UTC>.txt`) and redact 12-digit AWS account ids automatically.

| Evidence file | Produced by | Proves | Status |
|---|---|---|---|
| `ec2_live_verification.txt`, `aws_evidence_notes.txt` | team notes (summary of the live session) | T1, I-1 incident | existing (summary, not raw) |
| `security_probe_actual.txt` | team notes | allowed path; **invalid** sandbox probe explained | existing |
| `ebs_snapshot_evidence.txt` | console record | snapshot + restore + cleanup | existing |
| `s3_operational_evidence.txt` | CloudShell record | S3 versioning (2 versions) | existing |
| `aws_resources_recorded.md` | team record | resource identifiers | existing |
| `security_probe_external_*.txt` | `scripts/security_probe_external.sh <ip>` (outside network) | T6 allowed + 2 blocked paths | **to run** |
| `iam_denial_test_*.txt` | `scripts/iam_denial_test.sh` (on EC2) | T6/R3 allowed + denied IAM | **to run** |
| `cli_evidence_*.txt` | `scripts/cli_evidence.sh` | T7 CLI; AMI/type; routes; BPA | **to run** |
| `ops_snapshot_*.txt` | `scripts/ops_snapshot.sh` (on EC2) | T2, R8 status/logs/stats | **to run** |
| `persistence_test_*.txt` | `scripts/persistence_test.sh` | T3 | **to run** |
| `s3_demo_*.txt` | `scripts/s3_demo.sh` | T4 presigned 200 / unsigned 403 / expired 403 | **to run** |
| `ebs_restore_verify_*.txt` | `scripts/ebs_restore_verify.sh` | T5 sample file on restored volume | **to run** |
| `failure_scenario_*.txt` | `scripts/failure_scenario.sh` | T8 | **to run** |
| `image_compare_*.txt` | `scripts/image_compare.sh` | R6 measured comparison | **to run** |
| `teardown_*.txt` | `scripts/teardown.sh` | cleanup verified | **to run (last)** |

Note: `ec2_http_probe*.txt` from Milestone B were removed - they contained only headers and no results, so they were not evidence.
