#!/usr/bin/env bash
# Runs every EC2-side evidence script in order and leaves timestamped files in evidence/.
# RUN ON THE EC2 INSTANCE (needs Docker, the compose project, and the LabInstanceProfile).
#
# Usage (from anywhere):
#   BUCKET=<bucket> COMPOSE_DIR=/opt/campus-file-desk VOLUME_ID=vol-... ./scripts/run_all_evidence.sh
# Optional:
#   RUN_EBS=yes     also run ebs_restore_verify.sh (creates a temporary snapshot+volume, deleted by the script)
#   RUN_IMAGES=yes  also run image_compare.sh (builds two images; slow on a t3.micro, needs Dockerfile.singlestage)
#   SKIP_FAILURE=yes  skip failure_scenario.sh (it briefly stops the app/db containers; both recover)
# Not run here: security_probe_external.sh (must run from a DIFFERENT network) and teardown.sh CONFIRM=yes.
# Safe by design: no secrets are read or printed; every script records exit codes; one failure does not stop the others.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
: "${BUCKET:?Set BUCKET}"; : "${COMPOSE_DIR:?Set COMPOSE_DIR (folder containing compose.yaml)}"
export BUCKET COMPOSE_DIR AWS_REGION="${AWS_REGION:-us-east-1}"
source "$HERE/lib_evidence.sh"
INSTANCE_ID="${INSTANCE_ID:-$(imds instance-id)}"; AZ="${AZ:-$(imds placement/availability-zone)}"
export INSTANCE_ID AZ
echo "instance=$INSTANCE_ID az=$AZ bucket=$BUCKET compose_dir=$COMPOSE_DIR"
step() { echo; echo "================ $1 ================"; shift; "$@"; echo "[step exit code: $?]"; }

step "T7  cli_evidence"          "$HERE/cli_evidence.sh"
step "T2  ops_snapshot"          "$HERE/ops_snapshot.sh"
step "T6  iam_denial_test"       "$HERE/iam_denial_test.sh"
step "T4  s3_demo"               "$HERE/s3_demo.sh"
step "T3  persistence_test"      "$HERE/persistence_test.sh"
[[ "${SKIP_FAILURE:-}" == "yes" ]] || step "T8  failure_scenario" "$HERE/failure_scenario.sh"
if [[ "${RUN_EBS:-}" == "yes" ]]; then
  : "${VOLUME_ID:?Set VOLUME_ID for RUN_EBS=yes}"
  step "T5  ebs_restore_verify"  env CONFIRM=yes VOLUME_ID="$VOLUME_ID" "$HERE/ebs_restore_verify.sh"
fi
if [[ "${RUN_IMAGES:-}" == "yes" ]]; then step "R6  image_compare" "$HERE/image_compare.sh"; fi
step "R8  teardown (DRY-RUN only)" "$HERE/teardown.sh"

echo; echo "Evidence files written to: $EVIDENCE_DIR"; ls -1 "$EVIDENCE_DIR" | tail -25
echo "Next: from a DIFFERENT network run  scripts/security_probe_external.sh <EC2_PUBLIC_IP>  (see RUN_EVIDENCE.md)"
