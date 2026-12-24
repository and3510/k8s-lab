#!/bin/bash
# Snapshot do etcd em /var/backups/etcd, dentro da master-1.
# O arquivo contém todos os Secrets do cluster: não o coloque em /k8s-lab nem no git.
set -euo pipefail

DEST="/var/backups/etcd"
FILE="etcd-$(date +%Y%m%d-%H%M%S).db"
POD=$(kubectl -n kube-system get pods -l component=etcd -o jsonpath='{.items[0].metadata.name}')

# /var/lib/etcd é um hostPath: o que o pod grava ali aparece no disco da VM
kubectl -n kube-system exec "${POD}" -- etcdctl \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  snapshot save "/var/lib/etcd/${FILE}"

sudo install -d -m 0700 "${DEST}"
sudo mv "/var/lib/etcd/${FILE}" "${DEST}/${FILE}"
sudo chmod 600 "${DEST}/${FILE}"
echo "Backup salvo em ${DEST}/${FILE}"
