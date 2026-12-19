#!/usr/bin/env bash
# R8 / T8 - operational failure scenarios, diagnosis and recovery with measured recovery times.
#   F1  app container stopped (crash)       -> diagnose with compose ps/logs -> recover with `compose up -d`
#   F2  app process killed                  -> restart policy (unless-stopped) recovers it automatically
#   F3  database stopped                    -> /health returns 503 (dependency check) -> recover db, app self-heals
# RUN inside the compose project directory (EC2 or local). Safe: no data is deleted.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
cd "${COMPOSE_DIR:-$PWD}" || exit 2
[[ -f compose.yaml ]] || { echo "compose.yaml not found" >&2; exit 2; }
start_log failure_scenario
BASE="${BASE_URL:-http://127.0.0.1:8000}"
health() { curl -s -o /dev/null -m 3 -w '%{http_code}' "$BASE/health" 2>/dev/null; }
wait_ok() { local t0=$SECONDS; until [[ "$(health)" == "200" ]]; do sleep 1; (( SECONDS-t0 > 180 )) && { echo "TIMEOUT"; return 1; }; done; echo $((SECONDS-t0)); }

echo "##### Baseline"; run_cmd "baseline health" curl -s -w ' HTTP %{http_code}\n' "$BASE/health"

echo "##### F1: app container stopped"
run_cmd "inject failure" docker compose stop app
echo "health while down (expect 000/connection refused): $(health)"
run_cmd "diagnose: status"  docker compose ps -a
run_cmd "diagnose: logs"    docker compose logs --no-color --tail=15 app
t0=$SECONDS; docker compose up -d app >/dev/null 2>&1; rec=$(wait_ok)
echo "RECOVERY F1: health back to 200 after ${rec}s (command: docker compose up -d app)"; echo

echo "##### F2: app process killed -> restart policy"
# NOTE: `docker kill` / `docker compose kill` go through the Docker API and mark the container as manually stopped, which DISABLES the restart policy
# (measured on 2026-12-19: the app stayed down). A crash is simulated by SIGKILL-ing the app process on the host instead.
run_cmd "inject failure (SIGKILL of the app process on the host)" bash -c 'kill -9 "$(docker inspect -f "{{.State.Pid}}" "$(docker compose ps -q app)")"'
sleep 2; run_cmd "status right after the crash" docker compose ps -a
rec=$(wait_ok)
if [[ "$rec" =~ ^[0-9]+$ ]]; then echo "RECOVERY F2: automatic restart, health 200 after ~$((rec+2))s (restart: unless-stopped)"
else echo "RECOVERY F2: FAILED ($rec) - restart policy did not recover the app; recovering manually"; docker compose up -d app >/dev/null 2>&1; fi
run_cmd "restart count" docker inspect --format '{{.Name}} RestartCount={{.RestartCount}}' "$(docker compose ps -q app)"; echo

echo "##### F3: database stopped -> dependency visible in /health"
run_cmd "inject failure" docker compose stop db
sleep 3; echo "health with db down (expect 503): $(health)"
run_cmd "diagnose: app health detail" curl -s "$BASE/health"
docker compose up -d db >/dev/null 2>&1; rec=$(wait_ok)
echo "RECOVERY F3: health 200 after ${rec}s once db restarted"
run_cmd "final status" docker compose ps
