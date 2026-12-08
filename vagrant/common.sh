#!/bin/bash
# Preparação comum a todos os nós: containerd, sysctl, swap e kubeadm/kubelet/kubectl.
set -euo pipefail

K8S_VERSION="${K8S_VERSION:-v1.36}"

# Módulos e sysctl exigidos pela rede de pods (flannel)
cat > /etc/modules-load.d/k8s.conf <<MODULES
overlay
br_netfilter
MODULES
modprobe overlay
modprobe br_netfilter

cat > /etc/sysctl.d/k8s.conf <<SYSCTL
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
SYSCTL
sysctl --system

# containerd pelo repositório oficial do Docker
apt-get update
apt-get install -y ca-certificates curl gpg apt-transport-https
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
# shellcheck source=/dev/null
CODENAME=$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update
apt-get install -y containerd.io

# kubelet exige cgroup driver systemd
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl restart containerd

# Swap desligada agora e após reboot
swapoff -a
sed -i '/\sswap\s/ s/^/#/' /etc/fstab

# kubeadm, kubelet e kubectl (versão travada para não atualizar sozinha)
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_VERSION}/deb/ /" \
  > /etc/apt/sources.list.d/kubernetes.list
apt-get update
apt-get install -y kubelet kubeadm kubectl
apt-mark hold kubelet kubeadm kubectl

# Com duas interfaces (NAT + private_network), o kubelet precisa anunciar o IP da rede privada
NODE_IP=$(ip -4 -o addr show | awk '/172\.89\.0\./{print $4}' | cut -d/ -f1 | head -1)
if [ -n "${NODE_IP}" ]; then
  echo "KUBELET_EXTRA_ARGS=--node-ip=${NODE_IP}" > /etc/default/kubelet
  systemctl restart kubelet
fi
