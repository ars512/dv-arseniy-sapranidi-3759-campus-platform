#!/usr/bin/env bash
# Deploy one image tag to the cluster. Used by the CD workflow and by hand.
# Never deploys "latest": the tag must be a git SHA or a semver tag.
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: $0 <registry> <image-tag> <app-version>
  e.g. $0 123456789012.dkr.ecr.us-east-1.amazonaws.com 4f2a9c1... v0.2.0
Needs kubectl access (KUBECONFIG). Exit codes: 0 ok, 1 failure, 2 bad usage.
EOF
  exit 2
}

[ $# -eq 3 ] || usage
registry="$1"
tag="$2"
version="$3"
[ "$tag" != "latest" ] || { echo "refusing to deploy the 'latest' tag" >&2; exit 1; }

P="dv-arseniy-sapranidi-3759"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Render from a copy so the repository stays untouched.
cp -r k8s "$work/k8s"
mkdir -p "$work/ops"
cp ops/backup.sh ops/restore.sh ops/healthcheck.sh "$work/ops/"
sed -i \
  -e "s|REGISTRY/|${registry}/|" \
  -e "s|newTag: .*|newTag: ${tag}|" \
  -e "s|APP_VERSION=.*|APP_VERSION=${version}|" \
  -e "s|GIT_SHA=.*|GIT_SHA=${tag}|" \
  "$work/k8s/kustomization.yaml"

kubectl kustomize --load-restrictor=LoadRestrictionsNone "$work/k8s" | kubectl apply -f -
kubectl -n "$P" rollout status "deploy/${P}-app" --timeout=300s
echo "deployed ${registry}/${P}-campus-app:${tag} (${version})"
