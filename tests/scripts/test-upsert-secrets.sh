#!/usr/bin/env bash
# Tests for scripts/upsert-secrets.sh using stubbed `aws` and `terraform` commands.
# Run: bash tests/scripts/test-upsert-secrets.sh
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../../scripts/upsert-secrets.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STUBS="$WORK/stubs"
mkdir -p "$STUBS"

# --- stubs -------------------------------------------------------------------
cat > "$STUBS/aws" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$STUB_LOG"
echo "ENC=${AWS_CLI_FILE_ENCODING:-unset}" >> "$STUB_LOG"
sub="$2"
if [ "$sub" = "describe-secret" ]; then
  if [ "${STUB_DESCRIBE:-0}" = "0" ]; then exit 0; fi
  echo "An error occurred (ResourceNotFoundException) when calling the DescribeSecret operation" >&2
  exit 254
fi
if [ "$sub" = "put-secret-value" ] || [ "$sub" = "create-secret" ]; then
  prev=""
  for a in "$@"; do
    if [ "$prev" = "--secret-string" ]; then
      p="${a#file://}"
      cp "$p" "$STUB_CAPTURE"
    fi
    prev="$a"
  done
  exit 0
fi
exit 0
STUB
cat > "$STUBS/terraform" <<'STUB'
#!/usr/bin/env bash
echo "terraform $*" >> "$STUB_LOG"
if [ "$1" = "output" ] && [ "$2" = "-json" ] && [ "$3" = "secret_ids" ]; then
  [ -n "${STUB_TF_OUTPUT:-}" ] && { echo "$STUB_TF_OUTPUT"; exit 0; }
fi
echo "stub terraform: no output" >&2
exit 1
STUB
chmod +x "$STUBS/aws" "$STUBS/terraform"

# --- harness -----------------------------------------------------------------
PASS=0
FAIL=0
export STUB_LOG="$WORK/calls.log"
export STUB_CAPTURE="$WORK/captured.json"

reset() {
  : > "$STUB_LOG"
  rm -f "$STUB_CAPTURE"
  unset STUB_DESCRIBE STUB_TF_OUTPUT
}

run_script() {
  OUT="$(PATH="$STUBS:$PATH" bash "$SCRIPT" "$@" 2>&1)"
  RC=$?
}

check() { # name, condition-result (0 = ok)
  if [ "$2" -eq 0 ]; then PASS=$((PASS + 1)); echo "ok   $1"; else FAIL=$((FAIL + 1)); echo "FAIL $1"; fi
}

aws_calls() { grep -c '^secretsmanager' "$STUB_LOG" 2>/dev/null || true; }

# --- cases -------------------------------------------------------------------

reset; run_script
[ "$RC" -eq 1 ] && [ "$(aws_calls)" -eq 0 ]; check "no_args_fails_before_aws" $?

reset; run_script "$WORK/nope.env" --secret-id x
[ "$RC" -eq 1 ] && [ "$(aws_calls)" -eq 0 ]; check "missing_file_fails_before_aws" $?

reset
printf '# only a comment\n\n   \n' > "$WORK/empty.env"
run_script "$WORK/empty.env" --secret-id x
[ "$RC" -eq 1 ] && [ "$(aws_calls)" -eq 0 ] && [ ! -f "$STUB_CAPTURE" ]; check "empty_env_file_fails_without_overwrite" $?

reset
printf 'A=1\r\nB="two words"\r\n# comment\r\n\r\nC=x=y\r\nD=has#hash\r\nexport E=exported\r\nF='"'"'single quoted'"'"'\r\nSECRET=SUPERSECRET\r\n' > "$WORK/edge.env"
export STUB_DESCRIBE=0
run_script "$WORK/edge.env" --secret-id acme/prod/app
expected='{"A":"1","B":"two words","C":"x=y","D":"has#hash","E":"exported","F":"single quoted","SECRET":"SUPERSECRET"}'
actual="$(jq -cS . "$STUB_CAPTURE" 2>/dev/null)"
expected_sorted="$(echo "$expected" | jq -cS .)"
[ "$RC" -eq 0 ] && [ "$actual" = "$expected_sorted" ]; check "parses_edge_cases (quotes, =, #, CRLF, export, comments)" $?

# never prints values (stdout/stderr) and never passes them as aws arguments
[ "$RC" -eq 0 ] && [ -f "$STUB_CAPTURE" ] && ! echo "$OUT" | grep -q "SUPERSECRET" && ! grep -q "SUPERSECRET" "$STUB_LOG"; check "never_prints_values" $?

reset
printf 'A=1\n' > "$WORK/one.env"
export STUB_DESCRIBE=0
run_script "$WORK/one.env" --secret-id my/secret
grep -q 'put-secret-value --secret-id my/secret' "$STUB_LOG"; check "uses_secret_id_arg" $?

reset
unset AWS_CLI_FILE_ENCODING
export STUB_DESCRIBE=0
run_script "$WORK/one.env" --secret-id my/secret
[ "$RC" -eq 0 ] && grep -q '^ENC=UTF-8$' "$STUB_LOG" && ! grep -q '^ENC=unset$' "$STUB_LOG"; check "forces_utf8_file_encoding_for_aws_cli" $?

reset
export STUB_TF_OUTPUT='["acme/prod/app"]'
export STUB_DESCRIBE=0
run_script "$WORK/one.env"
[ "$RC" -eq 0 ] && grep -q 'put-secret-value --secret-id acme/prod/app' "$STUB_LOG"; check "falls_back_to_terraform_output_single" $?

reset
export STUB_TF_OUTPUT='["acme/prod/app","acme/prod/db"]'
run_script "$WORK/one.env"
[ "$RC" -eq 1 ] && [ "$(aws_calls)" -eq 0 ]; check "multiple_terraform_secrets_requires_secret_id" $?

reset
export STUB_DESCRIBE=1
run_script "$WORK/one.env" --secret-id brand/new
[ "$RC" -eq 0 ] && grep -q 'create-secret --name brand/new' "$STUB_LOG" && ! grep -q 'put-secret-value' "$STUB_LOG"; check "creates_secret_when_missing" $?

reset
printf 'BAD KEY=1\n' > "$WORK/bad.env"
run_script "$WORK/bad.env" --secret-id x
[ "$RC" -eq 1 ] && [ "$(aws_calls)" -eq 0 ]; check "invalid_key_name_fails_before_aws" $?

reset
printf 'api_key=lower\nAPI_KEY=upper\n' > "$WORK/case.env"
export STUB_DESCRIBE=0
run_script "$WORK/case.env" --secret-id x
[ "$RC" -eq 0 ] && [ "$(jq -cS . "$STUB_CAPTURE")" = '{"API_KEY":"upper","api_key":"lower"}' ]; check "case_colliding_keys_are_both_kept" $?

reset
printf 'G=plain # trailing comment\nH="quoted # keep" # real comment\nI=a#b\nJ='"'"'single # keep'"'"'   # c\nK=value\t# tab comment\nL="a"b"\n' > "$WORK/inline.env"
export STUB_DESCRIBE=0
run_script "$WORK/inline.env" --secret-id x
expected_inline="$(echo '{"G":"plain","H":"quoted # keep","I":"a#b","J":"single # keep","K":"value","L":"a\"b"}' | jq -cS .)"
[ "$RC" -eq 0 ] && [ "$(jq -cS . "$STUB_CAPTURE")" = "$expected_inline" ]; check "inline_comments_stripped_only_when_unquoted_or_after_quote" $?

echo
echo "passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
