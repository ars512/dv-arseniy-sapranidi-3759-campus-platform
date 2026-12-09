#!/usr/bin/env bash
# Create/refresh the "ecr-pull" image pull secret in the app namespace.
# Runs on the k3s server by a systemd timer, using the instance role (no keys).
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: NAMESPACE=<ns> AWS_DEFAULT_REGION=<region> $0
Needs kubectl access (KUBECONFIG) and aws credentials from the instance role.
EOF
  exit 2
}

[ $# -eq 0 ] || usage
: "${NAMESPACE:?NAMESPACE is required}"
: "${AWS_DEFAULT_REGION:?AWS_DEFAULT_REGION is required}"

account="$(aws sts get-caller-identity --query Account --output text)"
registry="${account}.dkr.ecr.${AWS_DEFAULT_REGION}.amazonaws.com"
password="$(aws ecr get-login-password)"

kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
# The token goes through stdin, never through the process list.
jq -n --arg r "$registry" --arg p "$password" '{auths: {($r): {username: "AWS", password: $p}}}' |
  kubectl -n "$NAMESPACE" create secret generic ecr-pull \
    --type=kubernetes.io/dockerconfigjson --from-file=.dockerconfigjson=/dev/stdin \
    --dry-run=client -o yaml | kubectl apply -f -
echo "ecr-pull refreshed for ${registry}"
