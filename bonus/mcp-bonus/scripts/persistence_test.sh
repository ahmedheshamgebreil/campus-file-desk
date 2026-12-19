#!/usr/bin/env bash
# T3 / R4 / R6 - persistence across container RECREATION (record in PostgreSQL + attachment in uploads/S3).
# Usage: cd <compose dir> && ../scripts/persistence_test.sh      (BASE_URL defaults to http://127.0.0.1:8000)
# Steps: create record -> upload attachment -> `docker compose down` (volumes untouched) -> `up -d` -> verify both survive.
# For the EC2 stop/start variant see README ("Persistence across EC2 stop/start"); use ./scripts/persistence_test.sh verify after reboot.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
cd "${COMPOSE_DIR:-$PWD}" || exit 2
BASE="${BASE_URL:-http://127.0.0.1:8000}"; STATE="$EVIDENCE_DIR/.persistence_state"
need curl; need python3
start_log persistence_test
wait_health() { for _ in $(seq 1 60); do [[ "$(curl -s -o /dev/null -w '%{http_code}' "$BASE/health")" == "200" ]] && return 0; sleep 2; done; return 1; }
json() { python3 -c "import json,sys; print(json.load(sys.stdin)$1)"; }

verify() {
  # shellcheck disable=SC1090
  source "$STATE"
  echo "--- verify: record ---"
  curl -s "$BASE/api/requests/$RID" | tee /dev/stderr | json "['title']" | grep -q "$TOKEN" && echo "RESULT: record survived -> PASS" || echo "RESULT: record missing -> FAIL"
  echo "--- verify: attachment ---"
  resp=$(curl -s -D- -o /tmp/dl.out "$BASE/api/attachments/$AID/download"); echo "$resp" | head -3
  if grep -q '"download_url"' /tmp/dl.out 2>/dev/null; then url=$(json "['download_url']" </tmp/dl.out); curl -s "$url" -o /tmp/dl.out; fi
  grep -q "$TOKEN" /tmp/dl.out && echo "RESULT: attachment content survived -> PASS" || echo "RESULT: attachment content mismatch -> FAIL"
}

if [[ "${1:-}" == "verify" ]]; then verify; exit 0; fi

TOKEN="persist-$(date +%s)"
echo "--- create record ---"
RID=$(curl -s -X POST "$BASE/api/requests" -H 'Content-Type: application/json' \
  -d "{\"title\":\"$TOKEN\",\"description\":\"persistence test\",\"requester_name\":\"Test User\",\"requester_email\":\"test@example.edu\",\"category\":\"test\"}" | json "['id']")
echo "request id: $RID"
echo "content $TOKEN" > /tmp/persist.txt
AID=$(curl -s -X POST "$BASE/api/requests/$RID/attachments" -F "file=@/tmp/persist.txt" | json "['id']")
echo "attachment id: $AID"
printf 'RID=%s\nAID=%s\nTOKEN=%s\n' "$RID" "$AID" "$TOKEN" > "$STATE"
run_cmd "container ids BEFORE recreation" docker compose ps -q
run_cmd "RECREATE: docker compose down (no -v) then up -d" bash -c "docker compose down && docker compose up -d"
wait_health || { echo "app did not become healthy"; exit 1; }
run_cmd "container ids AFTER recreation (must differ)" docker compose ps -q
verify
