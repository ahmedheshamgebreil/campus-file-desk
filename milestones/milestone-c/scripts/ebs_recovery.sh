#!/usr/bin/env bash
set -euo pipefail
: "${AWS_REGION:=us-east-1}"
: "${VOLUME_ID:?Set VOLUME_ID}"
SNAPSHOT_ID=$(aws ec2 create-snapshot --region "$AWS_REGION" --volume-id "$VOLUME_ID" --description "Campus File Desk evidence snapshot" --query SnapshotId --output text)
aws ec2 wait snapshot-completed --region "$AWS_REGION" --snapshot-ids "$SNAPSHOT_ID"
aws ec2 describe-snapshots --region "$AWS_REGION" --snapshot-ids "$SNAPSHOT_ID"
AZ=${AZ:?Set AZ for restored volume}
RESTORED_VOLUME_ID=$(aws ec2 create-volume --region "$AWS_REGION" --availability-zone "$AZ" --snapshot-id "$SNAPSHOT_ID" --volume-type gp3 --tag-specifications 'ResourceType=volume,Tags=[{Key=Name,Value=campus-file-desk-restored-evidence}]' --query VolumeId --output text)
aws ec2 wait volume-available --region "$AWS_REGION" --volume-ids "$RESTORED_VOLUME_ID"
printf 'SNAPSHOT_ID=%s\nRESTORED_VOLUME_ID=%s\n' "$SNAPSHOT_ID" "$RESTORED_VOLUME_ID"
