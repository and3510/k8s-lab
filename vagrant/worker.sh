#!/bin/bash
# Espera a API do master responder e entra no cluster.
set -euo pipefail

MASTER="192.168.56.11:6443"

# As VMs podem ser criadas em paralelo: o worker aguarda até 30 minutos
for _ in $(seq 1 180); do
  curl -ksf --connect-timeout 5 -o /dev/null "https://${MASTER}/healthz" && break
  echo "aguardando a API em ${MASTER}..."
  sleep 10
done

# Sem conferir o hash da CA: aceitável só porque a rede entre as VMs é isolada
kubeadm join "${MASTER}" \
  --token "${JOIN_TOKEN:?defina JOIN_TOKEN}" \
  --discovery-token-unsafe-skip-ca-verification
