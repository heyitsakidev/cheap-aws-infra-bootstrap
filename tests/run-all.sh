#!/usr/bin/env bash
# Runs every test in this repository. No AWS credentials are needed (AWS is mocked).
# Usage, from anywhere:  bash tests/run-all.sh
#
# Layout of tests/:
#   terraform/   Terraform tests (*.tftest.hcl): the root, bootstrap, and one file per module.
#                Run from the repository root with:
#                  terraform init -backend=false -test-directory=tests/terraform
#                  terraform test -test-directory=tests/terraform
#   functions/   CloudFront Function logic (Node)
#   scripts/     secrets upsert scripts (bash and PowerShell)
#   checks/      static checks: required variables, provider pins, .gitignore rules
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

TF_TESTS=tests/terraform
fail=0
step() { printf '\n== %s\n' "$*"; }
run() { "$@" || { echo "FAILED: $*"; fail=1; }; }
have() { command -v "$1" >/dev/null 2>&1; }

step "terraform fmt"
run terraform fmt -check -recursive

step "terraform init + validate (root)"
run terraform init -backend=false -input=false -test-directory="$TF_TESTS"
# -no-tests: plain `validate` also validates the test files, and the alarms test loads that
# module on its own (it needs the root's provider aliases), which validate cannot express.
# `terraform test` below runs those tests for real.
run terraform validate -no-tests

step "terraform init + validate (bootstrap)"
( cd bootstrap && terraform init -backend=false -input=false >/dev/null && terraform validate -no-tests ) || { echo "FAILED: bootstrap validate"; fail=1; }

step "terraform test (root, bootstrap and all modules)"
run terraform test -test-directory="$TF_TESTS"

step "static checks"
run bash tests/checks/required-variables.sh
run bash tests/checks/provider-pins.sh
if have git; then run bash tests/checks/gitignore-check.sh; else echo "SKIP gitignore-check (git not found)"; fi

step "CloudFront Functions (node)"
if have node; then run node tests/functions/functions.test.js; else echo "SKIP (node not found)"; fi

step "secrets script (bash)"
if have jq; then run bash tests/scripts/test-upsert-secrets.sh; else echo "SKIP (jq not found)"; fi

step "secrets script (PowerShell)"
if have powershell; then run powershell -NoProfile -File tests/scripts/test-upsert-secrets.ps1
elif have pwsh; then run pwsh -NoProfile -File tests/scripts/test-upsert-secrets.ps1
else echo "SKIP (PowerShell not found)"; fi

echo
if [ "$fail" -eq 0 ]; then echo "ALL TESTS PASSED"; else echo "SOME TESTS FAILED"; fi
exit "$fail"
