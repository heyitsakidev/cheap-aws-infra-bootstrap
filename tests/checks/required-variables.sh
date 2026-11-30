#!/usr/bin/env bash
# Verifies the required root variables exist and have NO default, so Terraform refuses
# to plan without them. Run from anywhere: bash tests/checks/required-variables.sh
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 1
fail=0
for var in strip_api_prefix project_name environment monthly_budget_usd alert_emails; do
  # Extract the variable block and look for a top-level `default =` line.
  block=$(awk -v v="$var" '
    $0 ~ "^variable \"" v "\" [{]" { inblock=1 }
    inblock { print }
    inblock && /^}/ { exit }
  ' variables.tf)
  if [ -z "$block" ]; then
    echo "FAIL $var is not declared"; fail=1
  elif echo "$block" | grep -qE '^\s{2}default\s*='; then
    echo "FAIL $var has a default"; fail=1
  else
    echo "ok   $var is required (no default)"
  fi
done
exit $fail
