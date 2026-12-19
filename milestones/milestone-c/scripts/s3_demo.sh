#!/usr/bin/env bash
set -euo pipefail
: "${AWS_REGION:=us-east-1}"
: "${S3_BUCKET:?Set S3_BUCKET}"
printf 'bucket=%s\n' "$S3_BUCKET"
aws s3api get-bucket-versioning --region "$AWS_REGION" --bucket "$S3_BUCKET"
aws s3api get-public-access-block --region "$AWS_REGION" --bucket "$S3_BUCKET"
TMP=$(mktemp)
printf 'Campus File Desk S3 evidence %s\n' "$(date -u +%FT%TZ)" > "$TMP"
aws s3 cp "$TMP" "s3://$S3_BUCKET/evidence/demo.txt" --region "$AWS_REGION"
aws s3api list-object-versions --region "$AWS_REGION" --bucket "$S3_BUCKET" --prefix evidence/demo.txt
rm -f "$TMP"
