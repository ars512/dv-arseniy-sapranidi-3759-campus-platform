#!/usr/bin/env bash
# MySQL backup to object storage (S3). Used by the Kubernetes CronJob and by hand.
#   dump   : mysqldump | gzip into BACKUP_DIR            (needs mysqldump)
#   upload : copy the newest dump to s3://BUCKET/mysql/  (needs aws CLI)
#   all    : both (default)
# Credentials: DB password from a file (never on the command line); AWS access
# comes from the instance role, no keys.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 [dump|upload|all]
Environment:
  DB_HOST, DB_NAME (default: campus), DB_USER (default: admin)
  DB_PASSWORD_FILE   file with the DB user's password
  BACKUP_BUCKET      target bucket (required for upload)
  BACKUP_DIR         local directory (default: /backup)
Exit codes: 0 ok, 1 failure, 2 bad usage.
EOF
  exit 2
}

stage="${1:-all}"
case "$stage" in dump | upload | all) ;; *) usage ;; esac

BACKUP_DIR="${BACKUP_DIR:-/backup}"
DB_NAME="${DB_NAME:-campus}"
DB_USER="${DB_USER:-admin}"

do_dump() {
  : "${DB_HOST:?DB_HOST is required}"
  : "${DB_PASSWORD_FILE:?DB_PASSWORD_FILE is required}"
  [ -r "$DB_PASSWORD_FILE" ] || { echo "cannot read $DB_PASSWORD_FILE" >&2; exit 1; }
  mkdir -p "$BACKUP_DIR"
  local file
  file="$BACKUP_DIR/${DB_NAME}-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
  # MYSQL_PWD keeps the password out of the process list.
  MYSQL_PWD="$(cat "$DB_PASSWORD_FILE")" mysqldump -h "$DB_HOST" -u "$DB_USER" \
    --single-transaction --no-tablespaces --routines --triggers "$DB_NAME" | gzip -9 >"$file"
  # An empty gzip is ~20 bytes: treat anything tiny as a failed dump.
  [ "$(stat -c %s "$file")" -gt 200 ] || { echo "dump looks empty: $file" >&2; rm -f "$file"; exit 1; }
  echo "dump ok: $file"
}

do_upload() {
  : "${BACKUP_BUCKET:?BACKUP_BUCKET is required}"
  local file
  file="$(find "$BACKUP_DIR" -maxdepth 1 -name "${DB_NAME}-*.sql.gz" -printf '%T@ %p\n' 2>/dev/null |
    sort -nr | head -n1 | cut -d' ' -f2- || true)"
  [ -n "$file" ] || { echo "no dump found in $BACKUP_DIR" >&2; exit 1; }
  aws s3 cp "$file" "s3://${BACKUP_BUCKET}/mysql/$(basename "$file")"
  echo "upload ok: s3://${BACKUP_BUCKET}/mysql/$(basename "$file")"
}

case "$stage" in
  dump) do_dump ;;
  upload) do_upload ;;
  all) do_dump && do_upload ;;
esac
