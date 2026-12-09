#!/usr/bin/env bash
# Install the cluster add-ons in the right order. Run it after `terraform apply` and
# `ops/set-secrets.sh`, with KUBECONFIG pointing at the cluster. The application itself
# is deployed by the CD pipeline (push to main) or with ops/deploy.sh.
#   1. External Secrets Operator   (syncs SSM secrets into the cluster)
#   2. secrets + namespace for monitoring
#   3. kube-prometheus-stack       (Prometheus, Alertmanager, Grafana, node exporters)
#   4. Loki and Alloy              (central logs, retention 7 days)
#   5. scrape targets, alert rules, MySQL exporter, dashboard
set -euo pipefail

usage() {
  cat >&2 <<EOF
Usage: KUBECONFIG=<file> $0
Needs kubectl and helm. Idempotent: safe to run again.
EOF
  exit 2
}

[ $# -eq 0 ] || usage
P="dv-arseniy-sapranidi-3759"
MON="${P}-mon"
cd "$(dirname "$0")/.."

helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

echo "1/5 External Secrets Operator"
helm upgrade --install "${P}-eso" external-secrets/external-secrets --version 2.15.0 \
  -n "${P}-eso" --create-namespace --set installCRDs=true --wait --timeout 5m

echo "2/5 monitoring namespace and secrets"
kubectl apply -f deploy/monitoring/extra.yaml 2>&1 | grep -v 'no matches for kind\|ensure CRDs' || true

echo "3/5 kube-prometheus-stack"
helm upgrade --install "${P}-kps" prometheus-community/kube-prometheus-stack --version 94.6.0 \
  -n "$MON" -f deploy/monitoring/values-kps.yaml --wait --timeout 9m

echo "4/5 Loki and Alloy"
helm upgrade --install "${P}-loki" grafana/loki --version 7.7.0 \
  -n "$MON" -f deploy/logging/values-loki.yaml --wait --timeout 6m
helm upgrade --install "${P}-alloy" grafana/alloy --version 1.16.0 \
  -n "$MON" -f deploy/logging/values-alloy.yaml --wait --timeout 4m

echo "5/5 scrape targets, alert rules, exporter, dashboard"
kubectl apply -k deploy/monitoring
echo "bootstrap done"
