#!/usr/bin/env bash
# Check that the app is alive (/healthz) and ready (/readyz). Exit 1 if not.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 [base-url]
  base-url   default: \$BASE_URL or http://localhost:8000
Exit codes: 0 healthy, 1 unhealthy, 2 bad usage.
EOF
  exit 2
}

[ $# -le 1 ] || usage
case "${1:-}" in -h | --help) usage ;; esac
base="${1:-${BASE_URL:-http://localhost:8000}}"

fail=0
for path in /healthz /readyz; do
  if body="$(curl -fsS --max-time 5 "${base}${path}")"; then
    echo "OK   ${path} ${body}"
  else
    echo "FAIL ${path}" >&2
    fail=1
  fi
done
exit "$fail"
