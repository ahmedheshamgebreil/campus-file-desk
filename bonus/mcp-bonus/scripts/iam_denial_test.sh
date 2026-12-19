#!/usr/bin/env bash
# T6 / R3 - IAM evidence. RUN ON THE EC2 INSTANCE (uses the LabInstanceProfile/LabRole; no access keys).
#
# Usage:  BUCKET=<bucket> AWS_REGION=us-east-1 ./scripts/iam_denial_test.sh
# Shows:  (1) the identity in use  (2) ALLOWED actions on S3  (3) DENIED actions (IAM user/role creation)
#         (4) the LabRole policy where readable.  Expected denied result: AccessDenied / UnauthorizedOperation.
# Safety: if a "denied" action unexpectedly succeeds, the script deletes what it created.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need aws
: "${BUCKET:?Set BUCKET}"; : "${AWS_REGION:=us-east-1}"; export AWS_DEFAULT_REGION="$AWS_REGION"
start_log iam_denial_test

run_cmd "Identity (expect assumed-role/LabRole via instance profile, no keys)" aws sts get-caller-identity
echo "### Credential source check (expect: no AWS_ACCESS_KEY_ID in the environment)"
[[ -z "${AWS_ACCESS_KEY_ID:-}" ]] && echo "AWS_ACCESS_KEY_ID is not set -> credentials come from the instance profile" || echo "WARNING: AWS_ACCESS_KEY_ID is set"
echo

echo "======== ALLOWED actions (expected: success) ========"
run_cmd "A-1 s3:ListBucket"            aws s3api head-bucket --bucket "$BUCKET"
run_cmd "A-2 s3:PutObject"             bash -c "echo iam-allowed-test-\$(date +%s) | aws s3 cp - s3://$BUCKET/evidence/iam-test.txt"
run_cmd "A-3 s3:GetObject"             aws s3 cp "s3://$BUCKET/evidence/iam-test.txt" -
run_cmd "A-4 s3:ListBucketVersions"    aws s3api list-object-versions --bucket "$BUCKET" --prefix evidence/iam-test.txt --max-items 3
run_cmd "A-5 ec2:DescribeInstances"    aws ec2 describe-instances --max-items 1 --query 'Reservations[].Instances[].InstanceId'

echo "======== DENIED actions (expected: AccessDenied / UnauthorizedOperation) ========"
run_cmd "D-1 iam:CreateUser" aws iam create-user --user-name cfd-denied-test
if aws iam get-user --user-name cfd-denied-test >/dev/null 2>&1; then
  echo "NOTE: D-1 unexpectedly succeeded; cleaning up"; aws iam delete-user --user-name cfd-denied-test
fi
run_cmd "D-2 iam:CreateRole" aws iam create-role --role-name cfd-denied-role --assume-role-policy-document '{"Version":"2012-10-17","Statement":[]}'
run_cmd "D-3 organizations:DescribeOrganization" aws organizations describe-organization

echo "======== LabRole policy analysis (documentation input for docs/iam_matrix.md) ========"
run_cmd "P-1 attached policies"  aws iam list-attached-role-policies --role-name LabRole
run_cmd "P-2 inline policies"    aws iam list-role-policies --role-name LabRole
echo "# If P-1/P-2 are denied, read the policy in the AWS Academy/IAM console (Roles > LabRole) and paste a screenshot into evidence/."
