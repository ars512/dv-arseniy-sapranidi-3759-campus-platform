#!/usr/bin/env bash
# Rotate the app_rw database password with no downtime:
#   1. MySQL dual password: the new password is added, the old one keeps working
#   2. the new value goes to SSM; External Secrets syncs it into the cluster
#   3. rolling restart of the app (it reads the password at startup)
#   4. the old MySQL password is discarded
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0
Environment: PREFIX (default dv-arseniy-sapranidi-3759), AWS_DEFAULT_REGION (default us-east-1)
Needs kubectl access to the cluster and AWS credentials that can write SSM parameters.
EOF
  exit 2
}

[ $# -eq 0 ] || usage
P="${PREFIX:-dv-arseniy-sapranidi-3759}"
export AWS_DEFAULT_REGION="${AWS_DEFAULT_REGION:-us-east-1}"
kc=(kubectl -n "$P")

# head closes the pipe early, tr then dies with SIGPIPE (141): that is expected, so ignore it under pipefail
rand() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1" || true; }
new="$(rand 8)-Rot9#$(rand 16)"

root_pw="$("${kc[@]}" get secret "${P}-db-secrets" -o jsonpath='{.data.mysql_root_password}' | base64 -d)"
mysql_root() { "${kc[@]}" exec -i "sts/${P}-mysql" -- env MYSQL_PWD="$root_pw" mysql -uroot "$@"; }

echo "1/4 MySQL: add the new password, keep the old one"
mysql_root -e "ALTER USER 'app_rw'@'%' IDENTIFIED BY '${new}' RETAIN CURRENT PASSWORD;"

echo "2/4 SSM: store the new password and wait for External Secrets"
aws ssm put-parameter --name "/${P}/app_rw_password" --type SecureString --value "$new" --overwrite >/dev/null
for _ in $(seq 1 40); do
  synced="$("${kc[@]}" get secret "${P}-app-secrets" -o jsonpath='{.data.db_password}' | base64 -d)"
  [ "$synced" = "$new" ] && break
  sleep 5
done
[ "$synced" = "$new" ] || { echo "secret did not sync in time" >&2; exit 1; }

echo "3/4 rolling restart of the app"
"${kc[@]}" rollout restart "deploy/${P}-app"
"${kc[@]}" rollout status "deploy/${P}-app" --timeout=180s

echo "4/4 MySQL: discard the old password"
mysql_root -e "ALTER USER 'app_rw'@'%' DISCARD OLD PASSWORD;"
echo "rotation done"
