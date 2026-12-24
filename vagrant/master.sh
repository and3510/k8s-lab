#!/bin/bash
# Inicializa o control-plane, instala o flannel e publica o comando de join
# em /vagrant (pasta compartilhada) para os workers.
set -euo pipefail

FLANNEL_VERSION="${FLANNEL_VERSION:-v0.28.11}"
LOCAL_PATH_VERSION="${LOCAL_PATH_VERSION:-v0.0.39}"

# Token de um cluster anterior faria os workers falharem no join
rm -f /vagrant/join-command.sh

cat > /root/kubeadm-config.yml <<KUBEADM
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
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
# Nas VMs a primeira interface é a NAT do VirtualBox, com o mesmo IP em todas.
# O flannel precisa usar a rede privada para os pods se falarem entre nós.
curl -fsSL "https://github.com/flannel-io/flannel/releases/download/${FLANNEL_VERSION}/kube-flannel.yml" \
  -o /root/kube-flannel.yml
sed -i 's/^\( *\)- --kube-subnet-mgr$/&\n\1- --iface-regex=^192\\.168\\.56\\./' /root/kube-flannel.yml
grep -q -- '--iface-regex' /root/kube-flannel.yml
kubectl apply -f /root/kube-flannel.yml

# StorageClass padrão: o kubeadm não traz nenhuma e o PVC do MySQL ficaria Pending
kubectl apply -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/${LOCAL_PATH_VERSION}/deploy/local-path-storage.yaml"
kubectl annotate storageclass local-path storageclass.kubernetes.io/is-default-class=true --overwrite

# O token gerado aqui expira em 24h e o arquivo NÃO deve ser versionado (.gitignore)
kubeadm token create --print-join-command > /vagrant/join-command.sh
chmod +x /vagrant/join-command.sh
