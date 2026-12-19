#!/usr/bin/env bash
# T5 / R4 - EBS snapshot -> restore -> VERIFY a sample file on the restored volume -> clean up. RUN ON THE EC2 INSTANCE.
#
# Usage:  CONFIRM=yes VOLUME_ID=vol-... INSTANCE_ID=i-... AZ=us-east-1a ./scripts/ebs_restore_verify.sh
# Steps:  1 write marker file on /mnt/campusdesk-data  2 snapshot + wait  3 create volume from snapshot (same AZ)
#         4 attach as /dev/sdg  5 mount READ-ONLY with nouuid (XFS UUID clash with the live volume)  6 compare marker
#         7 unmount/detach/delete restored volume (trap, runs even on failure).  Snapshot is kept unless DELETE_SNAPSHOT=yes.
# Cost:   one 8 GiB gp3 volume for a few minutes + snapshot storage (incremental). Needs CONFIRM=yes.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need aws; need lsblk
[[ "${CONFIRM:-}" == "yes" ]] || { echo "Set CONFIRM=yes (creates a temporary volume + snapshot)"; exit 2; }
: "${VOLUME_ID:?}"; : "${INSTANCE_ID:?}"; : "${AZ:?}"; : "${AWS_REGION:=us-east-1}"; export AWS_DEFAULT_REGION="$AWS_REGION"
DATA_MOUNT="${DATA_MOUNT:-/mnt/campusdesk-data}"; CHECK_MOUNT=/mnt/restore-check; DEV=/dev/sdg
start_log ebs_restore_verify
RESTORED=""; SNAP=""
cleanup() {
  echo "### cleanup"
  mountpoint -q "$CHECK_MOUNT" && sudo umount "$CHECK_MOUNT"
  if [[ -n "$RESTORED" ]]; then
    aws ec2 detach-volume --volume-id "$RESTORED" >/dev/null 2>&1
    aws ec2 wait volume-available --volume-ids "$RESTORED" && aws ec2 delete-volume --volume-id "$RESTORED" && echo "restored volume $RESTORED deleted"
  fi
  if [[ "${DELETE_SNAPSHOT:-no}" == "yes" && -n "$SNAP" ]]; then aws ec2 delete-snapshot --snapshot-id "$SNAP" && echo "snapshot $SNAP deleted"; else echo "snapshot $SNAP kept (set DELETE_SNAPSHOT=yes to remove)"; fi
}
trap cleanup EXIT

MARK="$DATA_MOUNT/uploads/restore-marker-$TS.txt"; TOKEN="restore-check-$TS"
echo "1. writing marker file: $MARK"; echo "$TOKEN" | sudo tee "$MARK" >/dev/null; sync
echo "2. creating snapshot of $VOLUME_ID"; T0=$SECONDS
SNAP=$(aws ec2 create-snapshot --volume-id "$VOLUME_ID" --description "campusdesk-restore-verify-$TS" --query SnapshotId --output text) || exit 1
aws ec2 wait snapshot-completed --snapshot-ids "$SNAP" && echo "snapshot $SNAP completed in $((SECONDS-T0))s"
run_cmd "snapshot details" aws ec2 describe-snapshots --snapshot-ids "$SNAP" --query 'Snapshots[].{Id:SnapshotId,State:State,Progress:Progress,Size:VolumeSize}'
echo "3. creating volume from snapshot in $AZ"
RESTORED=$(aws ec2 create-volume --availability-zone "$AZ" --snapshot-id "$SNAP" --volume-type gp3 \
  --tag-specifications 'ResourceType=volume,Tags=[{Key=Name,Value=campusdesk-restore-verify}]' --query VolumeId --output text) || exit 1
aws ec2 wait volume-available --volume-ids "$RESTORED"; echo "restored volume: $RESTORED"
BEFORE=$(lsblk -dno NAME | sort)
echo "4. attaching as $DEV"; aws ec2 attach-volume --volume-id "$RESTORED" --instance-id "$INSTANCE_ID" --device "$DEV" >/dev/null || exit 1
aws ec2 wait volume-in-use --volume-ids "$RESTORED"; sleep 5
NEWDEV=$(comm -13 <(echo "$BEFORE") <(lsblk -dno NAME | sort) | head -1); echo "new block device: /dev/$NEWDEV"
[[ -n "$NEWDEV" ]] || { echo "restored device not detected"; exit 1; }
echo "5. mounting read-only (nouuid)"; sudo mkdir -p "$CHECK_MOUNT"
PART="/dev/$NEWDEV"; [[ -b "${PART}p1" ]] && PART="${PART}p1"
sudo mount -o ro,nouuid "$PART" "$CHECK_MOUNT" || exit 1
run_cmd "restored volume contents" ls -la "$CHECK_MOUNT/uploads" 
echo "6. verifying marker"
if sudo grep -q "$TOKEN" "$CHECK_MOUNT/uploads/$(basename "$MARK")"; then echo "RESULT: marker file present on restored volume with identical content -> PASS"; else echo "RESULT: marker NOT found -> FAIL"; fi
