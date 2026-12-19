# Evidence collection

Only command output from the authorized environment belongs here. Do not add passwords, private keys, or invented results. Run `../scripts/capture_local_evidence.sh` for local Docker evidence, `../scripts/s3_demo.sh` for S3 evidence, and `../scripts/ebs_recovery.sh` for EBS snapshot/restore evidence.

Redactions applied to saved script output: AWS account id (`<ACCOUNT_ID>`), the administrator's public IP (`<ADMIN_IP>`) and the S3 canonical owner id. Nothing else is edited.
The first `cli_evidence_20261219T171112Z.txt` was taken before port 22 was restricted; `..T172347Z` and `..T173639Z` are after. The two earlier `failure_scenario_*` runs (`..T172437Z`, `..T173326Z`) used `docker compose kill` and show the app staying down (restart policy disabled by API-level kill); `..T174303Z` is the corrected run.
