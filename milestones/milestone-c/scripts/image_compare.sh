#!/usr/bin/env bash
# R6 - measured comparison: multi-stage + non-root + layer-cached image (Dockerfile) vs single-stage baseline (Dockerfile.singlestage).
# Usage (Docker-enabled host, from the project root that has the Dockerfiles):  ../../scripts/image_compare.sh
# Measures: final image size, cold build time, rebuild time after a code-only change, runtime user.
# Output: evidence/image_compare_<UTC>.txt. Label these numbers "measured" in the report, with the host/instance type used.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need docker
cd "${COMPOSE_DIR:-$PWD}" || exit 2
[[ -f Dockerfile && -f Dockerfile.singlestage ]] || { echo "Run from the project root containing both Dockerfiles" >&2; exit 2; }
start_log image_compare
run_cmd "docker version" docker version --format 'client={{.Client.Version}} server={{.Server.Version}}'
t() { local s=$SECONDS; "$@" >/dev/null 2>&1; echo $((SECONDS-s)); }

echo "== cold builds (--no-cache) =="
IMPROVED_COLD=$(t docker build --no-cache -f Dockerfile -t cfd:improved .)
BASE_COLD=$(t docker build --no-cache -f Dockerfile.singlestage -t cfd:baseline .)
echo "improved cold build: ${IMPROVED_COLD}s | baseline cold build: ${BASE_COLD}s"

echo "== rebuild after a code-only change (touch app/main.py) =="
cp app/main.py /tmp/main.py.bak; echo "# cache-test $(date +%s)" >> app/main.py
IMPROVED_RE=$(t docker build -f Dockerfile -t cfd:improved .)
BASE_RE=$(t docker build -f Dockerfile.singlestage -t cfd:baseline .)
cp /tmp/main.py.bak app/main.py
echo "improved rebuild: ${IMPROVED_RE}s | baseline rebuild: ${BASE_RE}s"

echo "== image size =="
docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}' | grep -E '^cfd:'
echo "== runtime user =="
echo -n "improved: "; docker run --rm --entrypoint id cfd:improved
echo -n "baseline: "; docker run --rm --entrypoint id cfd:baseline
echo
echo "Summary table (copy into the report; all values MEASURED on this host):"
echo "| Metric | Baseline (single-stage, root) | Improved (multi-stage, non-root, cached) |"
echo "|---|---|---|"
echo "| Cold build | ${BASE_COLD}s | ${IMPROVED_COLD}s |"
echo "| Code-only rebuild | ${BASE_RE}s | ${IMPROVED_RE}s |"
echo "| Size | see 'image size' above | see 'image size' above |"
