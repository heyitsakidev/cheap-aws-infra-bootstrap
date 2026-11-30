#!/usr/bin/env bash
# Verifies .gitignore ignores real env/state/vars files but keeps the committed samples.
# Run from anywhere: bash tests/checks/gitignore-check.sh. Needs git.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp "$ROOT/.gitignore" "$TMP/.gitignore"
cd "$TMP" && git init -q .

fail=0
ignored=(dev.env prod.env staging.env.local .env .env.local dev.tfvars bootstrap/terraform.tfvars
         dev.backend.hcl terraform.tfstate terraform.tfstate.backup .terraform/providers/x
         bootstrap/terraform.tfstate modules/s3/.terraform.lock.hcl node_modules/x/index.js
         .claude/settings.json .claude/settings.local.json)
kept=(sample.env scripts/sample.env .env.example sample.tfvars bootstrap/sample.tfvars
      backend.sample.hcl .terraform.lock.hcl bootstrap/.terraform.lock.hcl README.md)

for f in "${ignored[@]}"; do
  mkdir -p "$(dirname "$f")"; : > "$f"
  if git check-ignore -q "$f"; then echo "ok   ignored: $f"; else echo "FAIL should be ignored: $f"; fail=1; fi
done
for f in "${kept[@]}"; do
  mkdir -p "$(dirname "$f")"; : > "$f"
  if git check-ignore -q "$f"; then echo "FAIL should be kept: $f"; fail=1; else echo "ok   kept:    $f"; fi
done
exit $fail
