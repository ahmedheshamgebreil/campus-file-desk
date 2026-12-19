#!/usr/bin/env bash
# R7 / T7 - reusable AWS CLI evidence collector (>= 3 operations across EC2, EBS, S3 and VPC).
#
# Usage:   AWS_REGION=us-east-1 BUCKET=<bucket> [INSTANCE_ID=i-...] [VPC_ID=vpc-...] ./scripts/cli_evidence.sh
# Inputs:  BUCKET (required). INSTANCE_ID is auto-discovered from IMDSv2 when run on the instance.
# Expected: EC2 type/AMI/AZ, attached volumes, snapshots, VPC/subnet/route/SG/IGW details, S3 versioning + Block Public Access.
# Safety:  read-only (describe/get/list only); `set -u`, each call isolated so one failure does not hide the rest;
#          credentials come from the environment/instance profile only.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need aws
: "${AWS_REGION:=us-east-1}"; : "${BUCKET:?Set BUCKET}"; export AWS_DEFAULT_REGION="$AWS_REGION"
INSTANCE_ID="${INSTANCE_ID:-$(imds instance-id)}"
[[ -n "$INSTANCE_ID" ]] || { echo "Set INSTANCE_ID (not running on EC2?)" >&2; exit 2; }
start_log cli_evidence

echo "===== EC2 ====="
run_cmd "EC2-1 instance: AMI, type, AZ, subnet, public IP, instance profile, IMDS options" \
  aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query \
  'Reservations[].Instances[].{Id:InstanceId,AMI:ImageId,Type:InstanceType,AZ:Placement.AvailabilityZone,State:State.Name,Subnet:SubnetId,VPC:VpcId,PublicIp:PublicIpAddress,Profile:IamInstanceProfile.Arn,IMDSv2:MetadataOptions.HttpTokens,SGs:SecurityGroups[].GroupId}'
VPC_ID="${VPC_ID:-$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" --query 'Reservations[0].Instances[0].VpcId' --output text 2>/dev/null)}"
run_cmd "EC2-2 instance status checks" aws ec2 describe-instance-status --instance-ids "$INSTANCE_ID" --include-all-instances \
  --query 'InstanceStatuses[].{State:InstanceState.Name,System:SystemStatus.Status,Instance:InstanceStatus.Status}'

echo "===== EBS ====="
run_cmd "EBS-1 volumes attached to the instance" aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=$INSTANCE_ID" \
  --query 'Volumes[].{Id:VolumeId,Type:VolumeType,SizeGiB:Size,AZ:AvailabilityZone,Device:Attachments[0].Device,State:State}'
run_cmd "EBS-2 snapshots owned by this account" aws ec2 describe-snapshots --owner-ids self \
  --query 'Snapshots[].{Id:SnapshotId,Vol:VolumeId,State:State,Progress:Progress,Start:StartTime,Desc:Description}'

echo "===== VPC / network ====="
run_cmd "NET-1 VPC and CIDR"                 aws ec2 describe-vpcs --vpc-ids "$VPC_ID" --query 'Vpcs[].{Id:VpcId,Cidr:CidrBlock}'
run_cmd "NET-2 subnets"                      aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query 'Subnets[].{Id:SubnetId,Cidr:CidrBlock,AZ:AvailabilityZone,AutoPublicIp:MapPublicIpOnLaunch}'
run_cmd "NET-3 route tables (public must have 0.0.0.0/0->igw; private must NOT)" aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'RouteTables[].{Id:RouteTableId,Assoc:Associations[].SubnetId,Routes:Routes[].{Dest:DestinationCidrBlock,Target:GatewayId}}'
run_cmd "NET-4 internet gateway"             aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$VPC_ID" --query 'InternetGateways[].{Id:InternetGatewayId,State:Attachments[0].State}'
run_cmd "NET-5 security-group inbound rules (expect no 5432)" aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$VPC_ID" \
  --query 'SecurityGroups[].{Id:GroupId,Name:GroupName,Inbound:IpPermissions[].{Proto:IpProtocol,From:FromPort,To:ToPort,Cidr:IpRanges[].CidrIp}}'
run_cmd "NET-6 NAT gateways (expect none)"   aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$VPC_ID" --query 'NatGateways[].NatGatewayId'
run_cmd "NET-7 Elastic IPs (expect none unless approved)" aws ec2 describe-addresses --query 'Addresses[].AllocationId'

echo "===== S3 ====="
run_cmd "S3-1 versioning"                   aws s3api get-bucket-versioning --bucket "$BUCKET"
run_cmd "S3-2 Block Public Access (all four must be true)" aws s3api get-public-access-block --bucket "$BUCKET"
run_cmd "S3-3 default encryption"           aws s3api get-bucket-encryption --bucket "$BUCKET"
run_cmd "S3-4 object versions"              aws s3api list-object-versions --bucket "$BUCKET" --max-items 10 --query 'Versions[].{Key:Key,Version:VersionId,Latest:IsLatest,Size:Size}'
