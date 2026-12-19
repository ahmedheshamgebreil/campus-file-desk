#!/usr/bin/env bash
# R8 - cleanup checklist as a script. DRY-RUN by default: prints what exists and what WOULD be deleted.
# Usage:  AWS_REGION=us-east-1 INSTANCE_ID=i-.. BUCKET=.. [SNAPSHOT_IDS="snap-a snap-b"] [VOLUME_IDS="vol-.."] \
#         [VPC_ID=vpc-..] [DELETE_VPC=yes] [CONFIRM=yes] ./scripts/teardown.sh
# Order: instance -> volumes -> snapshots -> S3 (all versions + delete markers, then bucket) -> Elastic IPs -> (optional) VPC.
# Only run CONFIRM=yes AFTER all evidence has been collected and committed to the repository.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need aws
: "${AWS_REGION:=us-east-1}"; export AWS_DEFAULT_REGION="$AWS_REGION"
DO=0; [[ "${CONFIRM:-}" == "yes" ]] && DO=1
start_log teardown
act() { if [[ $DO -eq 1 ]]; then echo "RUN: $*"; "$@"; echo "[exit $?]"; else echo "DRY-RUN: $*"; fi; }
echo "Mode: $([[ $DO -eq 1 ]] && echo DELETE || echo DRY-RUN)"
echo "--- current resources ---"
run_cmd "instances"  aws ec2 describe-instances --query 'Reservations[].Instances[?State.Name!=`terminated`].{Id:InstanceId,State:State.Name}[]'
run_cmd "volumes"    aws ec2 describe-volumes --query 'Volumes[].{Id:VolumeId,State:State.Name,Size:Size}'
run_cmd "snapshots"  aws ec2 describe-snapshots --owner-ids self --query 'Snapshots[].{Id:SnapshotId,Size:VolumeSize}'
run_cmd "elastic IPs" aws ec2 describe-addresses --query 'Addresses[].{Alloc:AllocationId,Assoc:AssociationId}'
[[ -n "${BUCKET:-}" ]] && run_cmd "bucket object count" aws s3api list-object-versions --bucket "$BUCKET" --max-items 1000 --query 'length(Versions||`[]`)'

echo "--- actions ---"
[[ -n "${INSTANCE_ID:-}" ]] && { act aws ec2 terminate-instances --instance-ids "$INSTANCE_ID"; [[ $DO -eq 1 ]] && aws ec2 wait instance-terminated --instance-ids "$INSTANCE_ID"; }
for v in ${VOLUME_IDS:-}; do act aws ec2 delete-volume --volume-id "$v"; done
for s in ${SNAPSHOT_IDS:-}; do act aws ec2 delete-snapshot --snapshot-id "$s"; done
if [[ -n "${BUCKET:-}" ]]; then
  for kind in Versions DeleteMarkers; do
    while :; do
      aws s3api list-object-versions --bucket "$BUCKET" --max-items 1000 \
        --query "{Objects: ${kind}[].{Key:Key,VersionId:VersionId}}" --output json > /tmp/del.json 2>/dev/null
      grep -q '"Key"' /tmp/del.json || break
      act aws s3api delete-objects --bucket "$BUCKET" --delete file:///tmp/del.json >/dev/null
      [[ $DO -eq 1 ]] || break
    done
  done
  act aws s3api delete-bucket --bucket "$BUCKET"
fi
for a in $(aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].AllocationId' --output text 2>/dev/null); do act aws ec2 release-address --allocation-id "$a"; done
if [[ "${DELETE_VPC:-}" == "yes" && -n "${VPC_ID:-}" ]]; then
  echo "--- optional VPC removal (free resources; do last) ---"
  for igw in $(aws ec2 describe-internet-gateways --filters Name=attachment.vpc-id,Values="$VPC_ID" --query 'InternetGateways[].InternetGatewayId' --output text); do
    act aws ec2 detach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$VPC_ID"; act aws ec2 delete-internet-gateway --internet-gateway-id "$igw"; done
  for sn in $(aws ec2 describe-subnets --filters Name=vpc-id,Values="$VPC_ID" --query 'Subnets[].SubnetId' --output text); do act aws ec2 delete-subnet --subnet-id "$sn"; done
  for rt in $(aws ec2 describe-route-tables --filters Name=vpc-id,Values="$VPC_ID" --query 'RouteTables[?Associations[0].Main!=`true`].RouteTableId' --output text); do act aws ec2 delete-route-table --route-table-id "$rt"; done
  for sg in $(aws ec2 describe-security-groups --filters Name=vpc-id,Values="$VPC_ID" --query 'SecurityGroups[?GroupName!=`default`].GroupId' --output text); do act aws ec2 delete-security-group --group-id "$sg"; done
  act aws ec2 delete-vpc --vpc-id "$VPC_ID"
fi
echo "--- verify after CONFIRM=yes: re-run this script in dry-run mode; lists must be empty ---"
