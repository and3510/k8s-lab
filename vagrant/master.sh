#!/bin/bash
# Inicializa o control-plane, instala o flannel e a StorageClass padrão.
# O token de join (JOIN_TOKEN) vem do Vagrantfile.
set -euo pipefail

FLANNEL_VERSION="${FLANNEL_VERSION:-v0.28.11}"
LOCAL_PATH_VERSION="${LOCAL_PATH_VERSION:-v0.0.39}"

cat > /root/kubeadm-config.yml <<KUBEADM
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
bootstrapTokens:
  - token: "${JOIN_TOKEN:?defina JOIN_TOKEN}"
    ttl: "0s"
localAPIEndpoint:
  advertiseAddress: 192.168.56.11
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
# Nas VMs a primeira interface é a de gerência/NAT do Vagrant.
# O flannel precisa usar a rede privada para os pods se falarem entre nós.
curl -fsSL "https://github.com/flannel-io/flannel/releases/download/${FLANNEL_VERSION}/kube-flannel.yml" \
  -o /root/kube-flannel.yml
sed -i 's/^\( *\)- --kube-subnet-mgr$/&\n\1- --iface-regex=^192\\.168\\.56\\./' /root/kube-flannel.yml
grep -q -- '--iface-regex' /root/kube-flannel.yml
kubectl apply -f /root/kube-flannel.yml

# StorageClass padrão: o kubeadm não traz nenhuma e o PVC do MySQL ficaria Pending
kubectl apply -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/${LOCAL_PATH_VERSION}/deploy/local-path-storage.yaml"
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true --overwrite
