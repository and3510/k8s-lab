#!/bin/bash
# Inicializa o control-plane, instala o flannel e publica o comando de join
# em /vagrant (pasta compartilhada) para os workers.
set -euo pipefail

FLANNEL_VERSION="${FLANNEL_VERSION:-v0.28.11}"

cat > /root/kubeadm-config.yml <<KUBEADM
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
localAPIEndpoint:
  advertiseAddress: 172.89.0.11
  bindPort: 6443
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
networking:
  podSubnet: 10.244.0.0/16
---
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
cgroupDriver: systemd
KUBEADM

kubeadm init --config /root/kubeadm-config.yml

# kubectl para o usuário vagrant
mkdir -p /home/vagrant/.kube
cp /etc/kubernetes/admin.conf /home/vagrant/.kube/config
chown -R vagrant:vagrant /home/vagrant/.kube

export KUBECONFIG=/etc/kubernetes/admin.conf
kubectl apply -f "https://github.com/flannel-io/flannel/releases/download/${FLANNEL_VERSION}/kube-flannel.yml"

# O token gerado aqui expira em 24h e o arquivo NÃO deve ser versionado (.gitignore)
kubeadm token create --print-join-command > /vagrant/join-command.sh
chmod +x /vagrant/join-command.sh
