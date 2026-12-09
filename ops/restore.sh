#!/usr/bin/env bash
# Restore the MySQL database from a backup in object storage.
#   restore.sh latest                       newest backup
#   restore.sh mysql/campus-2026....sql.gz  a specific object key
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 <latest|object-key>
Environment:
  DB_HOST, DB_NAME (default: campus), DB_USER (default: admin)
  DB_PASSWORD_FILE   file with the DB user's password
  BACKUP_BUCKET      bucket with the backups
Exit codes: 0 ok, 1 failure, 2 bad usage.
EOF
  exit 2
}

[ $# -eq 1 ] || usage
target="$1"
: "${DB_HOST:?DB_HOST is required}"
: "${DB_PASSWORD_FILE:?DB_PASSWORD_FILE is required}"
: "${BACKUP_BUCKET:?BACKUP_BUCKET is required}"
DB_NAME="${DB_NAME:-campus}"
DB_USER="${DB_USER:-admin}"
[ -r "$DB_PASSWORD_FILE" ] || { echo "cannot read $DB_PASSWORD_FILE" >&2; exit 1; }

if [ "$target" = "latest" ]; then
  key="$(aws s3 ls "s3://${BACKUP_BUCKET}/mysql/" | awk '{print $4}' | grep '\.sql\.gz$' | sort | tail -n1 || true)"
  [ -n "$key" ] || { echo "no backups found in s3://${BACKUP_BUCKET}/mysql/" >&2; exit 1; }
  key="mysql/$key"
else
  key="$target"
fi

echo "restoring s3://${BACKUP_BUCKET}/${key} into ${DB_NAME}@${DB_HOST}"
aws s3 cp "s3://${BACKUP_BUCKET}/${key}" - | gunzip |
  MYSQL_PWD="$(cat "$DB_PASSWORD_FILE")" mysql -h "$DB_HOST" -u "$DB_USER" "$DB_NAME"
echo "restore ok"
