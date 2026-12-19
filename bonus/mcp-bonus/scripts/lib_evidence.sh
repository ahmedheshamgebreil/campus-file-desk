#!/usr/bin/env bash
# Shared helpers for evidence scripts (source this file; do not run it).
# - run_cmd records: the command, its exit code, and its (account-redacted) output.
# - Nothing here reads or prints credentials. Output is written under ./evidence/.
EVIDENCE_DIR="${EVIDENCE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/evidence}"
mkdir -p "$EVIDENCE_DIR"
TS="$(date -u +%Y%m%dT%H%M%SZ)"

redact() { sed -E 's/(^|[^0-9.])[0-9]{12}([^0-9]|$)/\1<ACCOUNT_ID>\2/g'; }     # AWS account ids are not secrets but need not be published

# start_log <name>  -> sets OUT and mirrors stdout to the evidence file
start_log() {
  OUT="$EVIDENCE_DIR/$1_${TS}.txt"
  exec > >(redact | tee "$OUT") 2>&1
  echo "# $1"
  echo "# Date (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "# Host: $(hostname)  User: $(id -un)"
  echo
}

# run_cmd <description> <command...>   (never aborts the script; records exit code)
run_cmd() {
  local desc="$1"; shift
  echo "### $desc"
  echo "\$ $*"
  local rc=0
  "$@" || rc=$?
  echo "[exit code: $rc]"
  echo
  return 0
}

need() { command -v "$1" >/dev/null 2>&1 || { echo "ERROR: '$1' is required but not installed" >&2; exit 2; }; }

# IMDSv2 helper: prints instance metadata value or nothing (never fails)
imds() {
  local t
  t=$(curl -s -m 2 -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60" 2>/dev/null) || return 0
  curl -s -m 2 -H "X-aws-ec2-metadata-token: $t" "http://169.254.169.254/latest/meta-data/$1" 2>/dev/null || true
}
