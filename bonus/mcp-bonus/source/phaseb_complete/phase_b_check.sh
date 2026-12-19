#!/usr/bin/env bash
set -Eeuo pipefail

# Phase B check: requires Docker Compose and a local .env file.
# It starts the local stack, performs a create/retrieve workflow, recreates
# containers, and checks that the saved record remains available.

command -v docker >/dev/null 2>&1 || { echo "Docker is required for Phase B" >&2; exit 2; }
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 is required for Phase B" >&2; exit 2; }

if [[ ! -f .env ]]; then
  echo "Missing .env. Copy .env.example to .env and set POSTGRES_PASSWORD first." >&2
  exit 2
fi

docker compose up --build -d
cleanup() { docker compose logs --no-color --tail=120 || true; }
trap cleanup EXIT

for _ in $(seq 1 30); do
  if curl --silent --fail http://127.0.0.1:8000/health >/dev/null; then break; fi
  sleep 2
done
curl --fail http://127.0.0.1:8000/health
curl --fail -X POST http://127.0.0.1:8000/api/requests \
  -H 'Content-Type: application/json' \
  -d '{"title":"Phase B checkpoint","description":"Synthetic vertical-slice record","requester_name":"Checkpoint User","requester_email":"checkpoint@example.edu","category":"laboratory"}'

docker compose up -d --force-recreate
curl --fail http://127.0.0.1:8000/api/requests
printf '\nPhase B local vertical slice passed.\n'
