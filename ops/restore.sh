#!/usr/bin/env bash
# Restore the MySQL database from a backup in object storage.
#   restore.sh latest                       newest backup
#   restore.sh mysql/campus-2026....sql.gz  a specific object key
# Stages (the Kubernetes Job uses one per container, each image has only one of the tools):
#   fetch : download the dump into BACKUP_DIR   (needs aws CLI)
#   load  : load that dump into MySQL           (needs mysql client)
#   all   : both (default)
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 <latest|object-key> [fetch|load|all]
Environment:
  DB_HOST, DB_NAME (default: campus), DB_USER (default: admin)
  DB_PASSWORD_FILE   file with the DB user's password (load)
  BACKUP_BUCKET      bucket with the backups (fetch)
  BACKUP_DIR         where the dump is kept between stages (default: /backup)
Exit codes: 0 ok, 1 failure, 2 bad usage.
EOF
  exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
target="$1"
stage="${2:-all}"
case "$stage" in fetch | load | all) ;; *) usage ;; esac

BACKUP_DIR="${BACKUP_DIR:-/backup}"
DB_NAME="${DB_NAME:-campus}"
DB_USER="${DB_USER:-admin}"
dump="$BACKUP_DIR/restore.sql.gz"

do_fetch() {
  : "${BACKUP_BUCKET:?BACKUP_BUCKET is required}"
  local key
  if [ "$target" = "latest" ]; then
    # newest object by LastModified, using only the aws CLI (no awk/grep needed in the image)
    key="$(aws s3api list-objects-v2 --bucket "$BACKUP_BUCKET" --prefix mysql/ \
      --query 'sort_by(Contents,&LastModified)[-1].Key' --output text 2>/dev/null || true)"
    { [ -n "$key" ] && [ "$key" != "None" ]; } || { echo "no backups found in s3://${BACKUP_BUCKET}/mysql/" >&2; exit 1; }
  else
    key="$target"
  fi
  mkdir -p "$BACKUP_DIR"
  echo "fetching s3://${BACKUP_BUCKET}/${key}"
  aws s3 cp "s3://${BACKUP_BUCKET}/${key}" "$dump"
}

do_load() {
  : "${DB_HOST:?DB_HOST is required}"
  : "${DB_PASSWORD_FILE:?DB_PASSWORD_FILE is required}"
  [ -r "$DB_PASSWORD_FILE" ] || { echo "cannot read $DB_PASSWORD_FILE" >&2; exit 1; }
  [ -s "$dump" ] || { echo "no dump at $dump (run the fetch stage first)" >&2; exit 1; }
  echo "loading $dump into ${DB_NAME}@${DB_HOST}"
  gunzip -c "$dump" | MYSQL_PWD="$(tr -d '\n' <"$DB_PASSWORD_FILE")" mysql -h "$DB_HOST" -u "$DB_USER" "$DB_NAME"
  echo "restore ok"
}

case "$stage" in
  fetch) do_fetch ;;
  load) do_load ;;
  all) do_fetch && do_load ;;
esac
