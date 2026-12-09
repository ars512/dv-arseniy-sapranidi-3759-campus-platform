#!/usr/bin/env bash
# Generate strong values and store them in AWS SSM Parameter Store (SecureString).
# Terraform only creates empty placeholders; real values never touch git or state.
# Passwords satisfy the variant policy (length >= 14, upper, lower, digit, symbol) and use
# only characters that are safe in SQL and URLs.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 [--force]
  Fills every placeholder under /<prefix>/ in SSM. Existing real values are kept
  unless --force is given.
Environment: PREFIX (default dv-arseniy-sapranidi-3759), AWS_DEFAULT_REGION (default us-east-1)
EOF
  exit 2
}

force=0
case "${1:-}" in
  "") ;;
  --force) force=1 ;;
  *) usage ;;
esac

PREFIX="${PREFIX:-dv-arseniy-sapranidi-3759}"
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"

# head closes the pipe early, tr then dies with SIGPIPE (141): that is expected, so ignore it under pipefail
rand() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1" || true; }
password() { echo "$(rand 8)-Aa1#$(rand 16)"; } # 29 chars, all classes, symbol included

for name in secret_key mysql_root_password admin_password app_rw_password app_ro_password \
  exporter_password clickhouse_password grafana_admin_password; do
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
