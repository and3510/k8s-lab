#!/bin/bash
# Prometheus + Grafana. Recomendado: workers com 4 GB (WORKER_MEM=4096).
set -euo pipefail

CHART_VERSION="${CHART_VERSION:-96.9.5}"
cd "$(dirname "$0")/.."

helm upgrade --install monitoring kube-prometheus-stack \
  --repo https://prometheus-community.github.io/helm-charts \
  --version "${CHART_VERSION}" \
  --namespace monitoring --create-namespace \
  --values monitoring/values.yaml --timeout 15m --wait

echo "Grafana: http://192.168.56.11:30030 (usuário: admin)"
echo "Senha:   kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d"
