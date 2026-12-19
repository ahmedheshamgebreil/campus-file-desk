#!/usr/bin/env bash
# Submission gate: fails while any ⟦FILL⟧ placeholder remains or a secret-looking string is present.
# Usage: ./scripts/check_placeholders.sh   (run from the repository root)
cd "$(dirname "$0")/.." || exit 2
rc=0
echo "== unresolved placeholders =="; grep -rn --include='*.md' --include='*.txt' '⟦' . && rc=1 || echo "none"
echo "== secret patterns =="
grep -rnE --exclude-dir=.git --exclude='check_placeholders.sh' '(AKIA[0-9A-Z]{16}|aws_secret_access_key|BEGIN (RSA |OPENSSH )?PRIVATE KEY|X-Amz-Signature=[0-9a-f]{20,})' . && rc=1 || echo "none"
echo "== .env files committed =="; find . -name '.env' -not -path './.git/*' | grep . && rc=1 || echo "none"
exit $rc
