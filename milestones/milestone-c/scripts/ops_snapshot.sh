#!/usr/bin/env bash
# R8 / T2 - operational snapshot. RUN ON THE EC2 INSTANCE inside the project directory (where compose.yaml is).
# Captures: container status/health, docker stats (CPU/mem), logs, disk/EBS mount, host listening ports,
# the ALLOWED internal path app->db over the Compose network, and EC2 status checks (CloudWatch substitute).
# Usage: cd /opt/campus-file-desk && ../../path/to/scripts/ops_snapshot.sh   (or set COMPOSE_DIR)
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
COMPOSE_DIR="${COMPOSE_DIR:-$PWD}"; cd "$COMPOSE_DIR" || exit 2
[[ -f compose.yaml ]] || { echo "compose.yaml not found in $COMPOSE_DIR" >&2; exit 2; }
start_log ops_snapshot
BASE="${BASE_URL:-http://127.0.0.1:8000}"
run_cmd "docker compose ps (status + health)"   docker compose ps
run_cmd "docker stats (one sample)"             docker stats --no-stream
run_cmd "app health endpoint"                   curl -s -w '\nHTTP %{http_code}\n' "$BASE/health"
run_cmd "runtime user inside app container (expect uid 10001, non-root)" docker compose exec -T app id
run_cmd "ALLOWED PATH app -> db over Compose network" docker compose exec -T app python -c \
  "import os,psycopg;c=psycopg.connect(os.environ['DATABASE_URL'].replace('+psycopg',''));print('db reachable:',c.execute('select 1').fetchone())"
run_cmd "published ports (expect only app 8000; none for db)" docker compose ps --format '{{.Service}} {{.Ports}}'
run_cmd "host listening sockets (expect NO 5432)" bash -c "ss -ltn | awk 'NR==1 || /:(22|80|443|5432|8000) /'"
run_cmd "EBS mount"                              bash -c "findmnt /mnt/campusdesk-data; lsblk -f; df -h /mnt/campusdesk-data"
run_cmd "persistent data directories"            bash -c "ls -ld /mnt/campusdesk-data/postgres /mnt/campusdesk-data/uploads"
run_cmd "app logs (tail 40)"                     docker compose logs --no-color --tail=40 app
run_cmd "db logs (tail 20)"                      docker compose logs --no-color --tail=20 db
if command -v aws >/dev/null; then
  IID="$(imds instance-id)"
  run_cmd "EC2 status checks"  aws ec2 describe-instance-status --instance-ids "$IID" --include-all-instances \
    --query 'InstanceStatuses[].{State:InstanceState.Name,System:SystemStatus.Status,Instance:InstanceStatus.Status}'
  run_cmd "CloudWatch CPU (may be denied in the lab -> use docker stats above)" aws cloudwatch get-metric-statistics \
    --namespace AWS/EC2 --metric-name CPUUtilization --dimensions Name=InstanceId,Value="$IID" \
    --start-time "$(date -u -d '-30 min' +%FT%TZ)" --end-time "$(date -u +%FT%TZ)" --period 300 --statistics Average
fi
