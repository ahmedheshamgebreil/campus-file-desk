# Producing the remaining evidence (about 20-30 minutes)

Every FILL placeholder in `docs/` needs the **actual output** of one of these runs. Nothing is typed in by hand: each script
writes a timestamped file under `evidence/`, redacts AWS account ids, and never prints credentials.

## 1. On the EC2 instance
```bash
cd /opt/campus-file-desk                 # the folder that contains compose.yaml (stack already running)
# copy this repo's scripts/ folder to the instance first (scp -r scripts ec2-user@<ip>:~/cfd-scripts)
export BUCKET=campus-file-desk-816832106194-20261217
export VOLUME_ID=vol-004ba1d0d7274eafb   # the data volume (check the console if the instance was recreated)
export COMPOSE_DIR=$PWD
RUN_EBS=yes RUN_IMAGES=yes ~/cfd-scripts/run_all_evidence.sh 2>&1 | tee run_all.log
```
* `RUN_IMAGES=yes` builds two images (a few minutes on a t3.micro, needs `Dockerfile.singlestage` in `COMPOSE_DIR`); drop it if the instance is too small.
* `failure_scenario.sh` briefly stops the app/db containers and brings them back (no data deleted). Use `SKIP_FAILURE=yes` to skip.
* `teardown.sh` runs in **dry-run** mode only.

## 2. From a different network (phone hotspot / home Wi-Fi - not the VPC, not a sandbox)
```bash
./scripts/security_probe_external.sh <EC2_PUBLIC_IP>
```
Expected: port 8000 reachable (A1), 5432 and 22 blocked (B1/B2), and a valid control port also blocked.

## 3. Copy the results back
`scp -r ec2-user@<ip>:~/cfd-scripts/../evidence/* evidence/` (or wherever `EVIDENCE_DIR` pointed) and send the new
`evidence/*_<UTC>.txt` files; the tables in `docs/` are then filled **from those files**.

## 4. Gate before submitting
`./scripts/check_placeholders.sh` must print `none` three times. Then delete the AWS resources with `scripts/teardown.sh` (`CONFIRM=yes`)
**only after** the evidence is saved.
