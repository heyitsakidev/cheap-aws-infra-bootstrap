#!/usr/bin/env bash
# Both deployable roots must constrain the AWS provider, so `terraform init -upgrade`
# cannot jump a major version. Run from anywhere: bash tests/checks/provider-pins.sh
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 1
fail=0
for f in provider.tf bootstrap/bootstrap.tf; do
  if awk '/required_providers/ {p=1} p && /version[[:space:]]*=[[:space:]]*"~> [0-9]+\.[0-9]+"/ {found=1} END {exit !found}' "$f"; then
    echo "ok   $f pins the aws provider"
  else
    echo "FAIL $f has no aws provider version constraint"; fail=1
  fi
done
exit $fail
