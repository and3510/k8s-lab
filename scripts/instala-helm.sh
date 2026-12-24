#!/bin/bash
# Instala o Helm na master-1.
set -euo pipefail

HELM_VERSION="${HELM_VERSION:-v4.3.3}"

curl -fsSL "https://raw.githubusercontent.com/helm/helm/${HELM_VERSION}/scripts/get-helm-4" \
  | DESIRED_VERSION="${HELM_VERSION}" bash
helm version --short
