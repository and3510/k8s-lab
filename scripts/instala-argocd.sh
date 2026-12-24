#!/bin/bash
# Argo CD exposto por NodePort. Recomendado: workers com 4 GB (WORKER_MEM=4096).
set -euo pipefail

ARGOCD_VERSION="${ARGOCD_VERSION:-v3.6.7}"

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
# --server-side: os CRDs passam do tamanho aceito pelo apply comum
kubectl apply -n argocd --server-side --force-conflicts \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/${ARGOCD_VERSION}/manifests/install.yaml"
kubectl -n argocd patch service argocd-server \
  -p '{"spec":{"type":"NodePort","ports":[{"name":"https","port":443,"nodePort":30443}]}}'
kubectl -n argocd rollout status deployment/argocd-server --timeout=15m

echo "Argo CD: https://192.168.56.11:30443 (usuário: admin, certificado autoassinado)"
echo "Senha:   kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
