#!/usr/bin/env bash
# Upsert the KEY=VALUE pairs of an env file into an AWS Secrets Manager secret
# (stored as ONE JSON object: {"KEY":"VALUE",...}).
#
# Usage: upsert-secrets.sh <env-file> [--secret-id <name-or-arn>]
#
#   <env-file>   REQUIRED. Always name it explicitly (dev.env, staging.env, prod.env, ...).
#                It is never defaulted, discovered, or derived.
#   --secret-id  Optional. If omitted, the id is read from `terraform output -json secret_ids`
#                in the current directory (whichever environment is initialized). If Terraform
#                reports more than one secret, pass --secret-id.
#
# Env file rules: KEY=VALUE per line; blank lines and lines starting with # are ignored;
# an optional leading `export `; the value is everything after the first `=`. A quoted value
# (single or double quotes) is taken literally between the quotes. An unquoted value ends at
# whitespace followed by `#` (inline comment); a `#` without leading whitespace is kept (a#b).
# Keys are case-sensitive. CRLF is accepted. Values are never printed.
#
# Exit codes: 0 ok, 1 usage/validation error, 2 AWS failure.
set -euo pipefail

usage() {
  echo "Usage: $(basename "$0") <env-file> [--secret-id <name-or-arn>]" >&2
}
die() { echo "error: $*" >&2; exit 1; }

env_file=""
secret_id=""
while [ $# -gt 0 ]; do
  case "$1" in
    --secret-id)
      [ $# -ge 2 ] || { usage; die "--secret-id needs a value"; }
      secret_id="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) usage; die "unknown option: $1" ;;
    *)
      [ -z "$env_file" ] || { usage; die "only one env file may be given"; }
      env_file="$1"; shift ;;
  esac
done

[ -n "$env_file" ] || { usage; die "the env file is required (e.g. dev.env, prod.env)"; }
[ -f "$env_file" ] || die "env file not found: $env_file"
command -v jq >/dev/null 2>&1 || die "jq is required (https://jqlang.org)"

tmpdir="$(mktemp -d)"
chmod 700 "$tmpdir"
trap 'rm -rf "$tmpdir"' EXIT
pairs="$tmpdir/pairs.tsv"
payload="$tmpdir/payload.json"
: > "$pairs"

# --- parse -------------------------------------------------------------------
lineno=0
count=0
while IFS= read -r line || [ -n "$line" ]; do
  lineno=$((lineno + 1))
  line="${line%$'\r'}"
  # trim leading whitespace
  line="${line#"${line%%[![:space:]]*}"}"
  [ -z "$line" ] && continue
  case "$line" in \#*) continue ;; esac
  line="${line#export }"
  case "$line" in
    *=*) ;;
    *) die "line $lineno: expected KEY=VALUE" ;;
  esac
  key="${line%%=*}"
  value="${line#*=}"
  key="${key%"${key##*[![:space:]]}"}"
  [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "line $lineno: invalid key name"
  # trim surrounding whitespace of the value
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  first="${value:0:1}"
  if [ "$first" = '"' ] || [ "$first" = "'" ]; then
    # Quoted: take the text up to the first closing quote when only whitespace or a
    # `# comment` follows it. Otherwise fall back to stripping one outer pair of quotes.
    handled=0
    rest="${value:1}"
    case "$rest" in
      *"$first"*)
        before="${rest%%"$first"*}"
        after="${rest#*"$first"}"
        after="${after#"${after%%[![:space:]]*}"}"
        if [ -z "$after" ] || [ "${after:0:1}" = "#" ]; then
          value="$before"
          handled=1
        fi
        ;;
    esac
    if [ "$handled" -eq 0 ] && [ "${#value}" -ge 2 ] && [ "${value: -1}" = "$first" ]; then
      value="${value:1:${#value}-2}"
    fi
  else
    # Unquoted: whitespace followed by # starts an inline comment (a # with no
    # whitespace before it is part of the value, e.g. a#b).
    value="${value%%[[:space:]]#*}"
    value="${value%"${value##*[![:space:]]}"}"
  fi
  printf '%s\t%s\n' "$key" "$value" >> "$pairs"
  count=$((count + 1))
done < "$env_file"

[ "$count" -gt 0 ] || die "no KEY=VALUE pairs found in $env_file; refusing to overwrite the secret with an empty value"

jq -Rn '[inputs | select(length > 0) | split("\t") | {(.[0]): (.[1:] | join("\t"))}] | add' "$pairs" > "$payload"
chmod 600 "$payload"

# --- resolve the target secret ----------------------------------------------
if [ -z "$secret_id" ]; then
  tf_json="$(terraform output -json secret_ids 2>/dev/null)" \
    || die "no --secret-id given and 'terraform output -json secret_ids' failed (run from an initialized environment, or pass --secret-id)"
  n="$(echo "$tf_json" | jq 'length')"
  if [ "$n" -eq 1 ]; then
    secret_id="$(echo "$tf_json" | jq -r '.[0]')"
  elif [ "$n" -eq 0 ]; then
    die "Terraform reports no secrets; pass --secret-id"
  else
    die "Terraform reports $n secrets; pass --secret-id to choose one"
  fi
fi

# AWS CLI on Windows needs a Windows-style path in file://
payload_uri="file://$payload"
if command -v cygpath >/dev/null 2>&1; then
  payload_uri="file://$(cygpath -m "$payload")"
fi

# --- upsert ------------------------------------------------------------------
# The payload is UTF-8 JSON. AWS CLI v2 reads file:// text in the locale encoding
# (cp1252 on most Windows machines), which would silently corrupt non-ASCII values.
export AWS_CLI_FILE_ENCODING=UTF-8
err="$tmpdir/aws.err"
if aws secretsmanager describe-secret --secret-id "$secret_id" >/dev/null 2>"$err"; then
  aws secretsmanager put-secret-value --secret-id "$secret_id" --secret-string "$payload_uri" >/dev/null \
    || { echo "error: put-secret-value failed" >&2; exit 2; }
  echo "Updated secret '$secret_id' with $count key(s)."
elif grep -q "ResourceNotFoundException" "$err"; then
  aws secretsmanager create-secret --name "$secret_id" --secret-string "$payload_uri" >/dev/null \
    || { echo "error: create-secret failed" >&2; exit 2; }
  echo "Created secret '$secret_id' with $count key(s)."
else
  echo "error: could not describe secret '$secret_id':" >&2
  cat "$err" >&2
  exit 2
fi
