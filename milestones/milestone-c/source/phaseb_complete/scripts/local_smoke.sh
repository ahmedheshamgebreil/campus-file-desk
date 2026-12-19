#!/usr/bin/env bash
set -Eeuo pipefail
base=${BASE_URL:-http://127.0.0.1:8000}
command -v curl >/dev/null || { echo 'curl is required' >&2; exit 2; }
curl --fail --silent "$base/health" | tee /tmp/campusdesk-health.json
payload='{"title":"Phase B checkpoint","description":"Synthetic vertical-slice record","requester_name":"Checkpoint User","requester_email":"checkpoint@example.edu","category":"laboratory"}'
response=$(curl --fail --silent --show-error -X POST "$base/api/requests" -H 'Content-Type: application/json' -d "$payload")
printf '%s\n' "$response" | tee /tmp/campusdesk-created.json
id=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])' <<<"$response")
list=$(curl --fail --silent --show-error "$base/api/requests")
python3 -c 'import json,sys; items=json.load(sys.stdin); expected=sys.argv[1]; assert any(str(x["id"]) == expected for x in items), "created request was not returned"; print("create/retrieve assertion passed")' "$id" <<<"$list"
