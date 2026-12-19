#!/usr/bin/env bash
# T6 / R2 - network boundary test. RUN FROM AN INDEPENDENT NETWORK (phone hotspot, home Wi-Fi),
# NOT from inside the VPC and NOT from a sandbox that intercepts TCP (see evidence/security_probe_actual.txt).
#
# Usage:   ./scripts/security_probe_external.sh <EC2_PUBLIC_IP> [APP_PORT]
# Inputs:  EC2 public IPv4 (changes after every stop/start - re-check it).
# Output:  evidence/security_probe_external_<UTC>.txt  with command / expected / actual / PASS-FAIL per test.
# Notes:   uses only bash + curl + timeout; no credentials. A closed/filtered port is reported as BLOCKED.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
IP="${1:?usage: $0 <EC2_PUBLIC_IP> [APP_PORT]}"; APP_PORT="${2:-8000}"
need curl; need timeout
start_log security_probe_external
echo "# Target: $IP   (run from an independent network; source IP intentionally not recorded)"
echo

probe_tcp() { timeout 6 bash -c "exec 3<>/dev/tcp/$IP/$1" 2>/dev/null; }   # 0 = connection accepted

echo "### Control test (validity check): unused port 65000 must NOT connect"
probe_tcp 65000; ctl=$?
if [[ $ctl -eq 0 ]]; then
  echo "RESULT: INVALID - the control port accepted a connection. This network intercepts TCP; results below are NOT valid."
  echo "        Re-run from another network (e.g. mobile hotspot)."
else
  echo "RESULT: control port blocked/timeout (exit $ctl) -> this network path is trustworthy"
fi
echo

echo "ID | Test | Command | Expected | Actual | Result"
echo "---|------|---------|----------|--------|-------"
# A1 allowed path
code=$(curl -s -o /dev/null -m 8 -w '%{http_code}' "http://$IP:$APP_PORT/health" || true)
[[ "$code" == "200" ]] && r=PASS || r=FAIL
echo "A1 | Allowed: browser/curl -> app | curl http://$IP:$APP_PORT/health | HTTP 200 | HTTP ${code:-none} | $r"
# B1 blocked PostgreSQL
probe_tcp 5432; rc=$?
[[ $rc -ne 0 ]] && r=PASS || r=FAIL
echo "B1 | Blocked: external -> PostgreSQL 5432 | bash -c 'exec 3<>/dev/tcp/$IP/5432' | connection refused/timeout | $([[ $rc -eq 0 ]] && echo 'CONNECTED' || echo "blocked (exit $rc)") | $r"
# B2 blocked SSH from an unauthorised source
probe_tcp 22; rc=$?
[[ $rc -ne 0 ]] && r=PASS || r=FAIL
echo "B2 | Blocked: SSH from unauthorised source | bash -c 'exec 3<>/dev/tcp/$IP/22' | connection refused/timeout | $([[ $rc -eq 0 ]] && echo 'CONNECTED' || echo "blocked (exit $rc)") | $r"
echo
echo "# If the control test was INVALID, mark all results above as not valid and repeat."
