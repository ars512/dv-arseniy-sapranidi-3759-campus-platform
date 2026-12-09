#!/usr/bin/env bash
# Generate strong values and store them in AWS SSM Parameter Store (SecureString).
# Terraform only creates empty placeholders; real values never touch git or state.
# Passwords satisfy the variant policy (length >= 14, upper, lower, digit, symbol) and use
# only characters that are safe in SQL and URLs.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 [--force] [--only <name>]
  Fills every placeholder under /<prefix>/ in SSM. Existing real values are kept
  unless --force is given. --only limits it to one secret (e.g. exporter_password).
Environment: PREFIX (default dv-arseniy-sapranidi-3759), AWS_DEFAULT_REGION (default us-east-1)
EOF
  exit 2
}

force=0
only=""
while [ $# -gt 0 ]; do
  case "$1" in
    --force) force=1 ;;
    --only) only="${2:-}"; [ -n "$only" ] || usage; shift ;;
    *) usage ;;
  esac
  shift
done

PREFIX="${PREFIX:-dv-arseniy-sapranidi-3759}"
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

# head closes the pipe early, tr then dies with SIGPIPE (141): that is expected, so ignore it under pipefail
rand() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1" || true; }
# 29 chars with every character class. "_" is the symbol: unlike "#" or "%" it is safe in
# SQL, URLs, ini files (my.cnf) and shell without any quoting.
password() { echo "$(rand 8)-Aa1_$(rand 16)"; }

for name in secret_key mysql_root_password admin_password app_rw_password app_ro_password \
  exporter_password clickhouse_password grafana_admin_password; do
  [ -z "$only" ] || [ "$only" = "$name" ] || continue
  param="/${PREFIX}/${name}"
  current="$(aws ssm get-parameter --name "$param" --with-decryption --query Parameter.Value --output text 2>/dev/null || true)"
  if [ -n "$current" ] && [ "$current" != "PLACEHOLDER-set-outside-terraform" ] && [ "$force" -eq 0 ]; then
    echo "keep   $param"
    continue
  fi
  if [ "$name" = "secret_key" ]; then value="$(rand 64)"; else value="$(password)"; fi
  aws ssm put-parameter --name "$param" --type SecureString --value "$value" --overwrite >/dev/null
  echo "set    $param"
done
