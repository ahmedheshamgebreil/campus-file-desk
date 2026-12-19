#!/usr/bin/env bash
set -euo pipefail
mkdir -p evidence
docker compose config > evidence/compose-config.txt
docker compose ps > evidence/compose-ps.txt
docker compose images > evidence/compose-images.txt
docker compose logs --no-color --tail=200 > evidence/compose-logs.txt
docker stats --no-stream > evidence/docker-stats.txt
docker compose exec -T app id > evidence/app-id.txt
curl --fail http://127.0.0.1:8000/health > evidence/local-health.json
