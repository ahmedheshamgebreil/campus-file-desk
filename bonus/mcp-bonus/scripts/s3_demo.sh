#!/usr/bin/env bash
# T4 / R5 - S3 versioning + controlled access demo. Run in CloudShell, locally with temporary lab credentials, or on EC2.
#
# Usage:  BUCKET=<bucket> AWS_REGION=us-east-1 ./scripts/s3_demo.sh
# Shows:  Block Public Access ON; versioning ON; object changed -> 2 versions; old version still retrievable;
#         presigned URL works (HTTP 200); the SAME object WITHOUT a signature is denied (HTTP 403);
#         a short-lived presigned URL stops working after it expires (HTTP 403).
# Safety: writes only under evidence/ in the bucket; temp files in $TMPDIR; no credentials printed or stored.
set -uo pipefail
source "$(dirname "$0")/lib_evidence.sh"
need aws; need curl
: "${BUCKET:?Set BUCKET}"; : "${AWS_REGION:=us-east-1}"; export AWS_DEFAULT_REGION="$AWS_REGION"
KEY="evidence/demo-$(date +%s).txt"; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
start_log s3_demo

run_cmd "1. Block Public Access (expect all four = true)" aws s3api get-public-access-block --bucket "$BUCKET"
run_cmd "2. Versioning (expect Status: Enabled)"          aws s3api get-bucket-versioning --bucket "$BUCKET"
echo "Campus File Desk S3 evidence version 1" > "$TMP/v1.txt"
echo "Campus File Desk S3 evidence version 2 (changed)" > "$TMP/v2.txt"
run_cmd "3. Upload version 1" aws s3 cp "$TMP/v1.txt" "s3://$BUCKET/$KEY"
run_cmd "4. Upload version 2 to the SAME key" aws s3 cp "$TMP/v2.txt" "s3://$BUCKET/$KEY"
run_cmd "5. List versions (expect 2)" aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" \
  --query 'Versions[].{Version:VersionId,Latest:IsLatest,Size:Size,Modified:LastModified}'
OLD=$(aws s3api list-object-versions --bucket "$BUCKET" --prefix "$KEY" --query 'Versions[?IsLatest==`false`].VersionId | [0]' --output text)
echo "### 6. Retrieve the PRIOR version ($OLD) - content must be version 1"
aws s3api get-object --bucket "$BUCKET" --key "$KEY" --version-id "$OLD" "$TMP/old.txt" >/dev/null && cat "$TMP/old.txt"
echo "### 7. Retrieve the CURRENT version - content must be version 2"
aws s3 cp "s3://$BUCKET/$KEY" - ; echo

echo "### 8. Controlled access: presigned URL (expires in 120 s)"
URL=$(aws s3 presign "s3://$BUCKET/$KEY" --expires-in 120)
echo "presigned URL generated (query string omitted from evidence on purpose): ${URL%%\?*}?<signature>"
code=$(curl -s -o "$TMP/p.txt" -w '%{http_code}' "$URL"); echo "GET with presigned URL -> HTTP $code (expected 200)"; cat "$TMP/p.txt"; echo
echo "### 9. DENIED: same object, no signature"
code=$(curl -s -o /dev/null -w '%{http_code}' "https://$BUCKET.s3.$AWS_REGION.amazonaws.com/$KEY"); echo "GET without signature -> HTTP $code (expected 403)"
echo "### 10. Expiry: 5-second URL, wait 8 s"
SHORT=$(aws s3 presign "s3://$BUCKET/$KEY" --expires-in 5); sleep 8
code=$(curl -s -o /dev/null -w '%{http_code}' "$SHORT"); echo "GET with EXPIRED presigned URL -> HTTP $code (expected 403)"
echo; echo "Result summary: versions>=2, old version retrievable, presigned=200, unsigned=403, expired=403 -> compare lines above."
