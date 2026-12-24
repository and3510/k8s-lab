#!/bin/bash
# Preparação comum a todos os nós: containerd, sysctl, swap e kubeadm/kubelet/kubectl.
set -euo pipefail

K8S_VERSION="${K8S_VERSION:-v1.36}"
# O Kubernetes 1.36 exige containerd 2.x; o pacote do Ubuntu 22.04 ainda é 1.x.
CONTAINERD_VERSION="${CONTAINERD_VERSION:-2.3.9}"

# Na primeira subida, espera o cloud-init e o apt automático liberarem o sistema
cloud-init status --wait >/dev/null || true
echo 'DPkg::Lock::Timeout "300";' > /etc/apt/apt.conf.d/99lab-lock
chsh -s /bin/bash vagrant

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

# Módulo usado pelo kube-network-policies (NetworkPolicy)
echo nfnetlink_queue >> /etc/modules-load.d/k8s.conf
modprobe nfnetlink_queue 2>/dev/null || {
  apt-get update
  apt-get install -y "linux-modules-extra-$(uname -r)" && modprobe nfnetlink_queue
} || echo "aviso: nfnetlink_queue indisponível, NetworkPolicy pode não funcionar"

# containerd: binário oficial do projeto (sem Docker). O runc vem do Ubuntu e
# os plugins CNI chegam com o pacote kubernetes-cni, dependência do kubelet.
apt-get update
apt-get install -y ca-certificates curl gpg apt-transport-https runc
install -m 0755 -d /etc/apt/keyrings /etc/containerd

ARCH=$(dpkg --print-architecture)
TARBALL="containerd-${CONTAINERD_VERSION}-linux-${ARCH}.tar.gz"
BASE_URL="https://github.com/containerd/containerd/releases/download/v${CONTAINERD_VERSION}"
TMP_DIR=$(mktemp -d)
curl -fsSL "${BASE_URL}/${TARBALL}" -o "${TMP_DIR}/${TARBALL}"
curl -fsSL "${BASE_URL}/${TARBALL}.sha256sum" -o "${TMP_DIR}/${TARBALL}.sha256sum"
(cd "${TMP_DIR}" && sha256sum -c "${TARBALL}.sha256sum")
tar -C /usr/local -xzf "${TMP_DIR}/${TARBALL}"
rm -rf "${TMP_DIR}"
curl -fsSL "https://raw.githubusercontent.com/containerd/containerd/v${CONTAINERD_VERSION}/containerd.service" \
  -o /etc/systemd/system/containerd.service
systemctl daemon-reload
systemctl enable containerd

# kubelet exige cgroup driver systemd
/usr/local/bin/containerd config default > /etc/containerd/config.toml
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
NODE_IP=$(ip -4 -o addr show | awk '/192\.168\.56\./{print $4}' | cut -d/ -f1 | head -1)
if [ -n "${NODE_IP}" ]; then
  echo "KUBELET_EXTRA_ARGS=--node-ip=${NODE_IP}" > /etc/default/kubelet
  systemctl restart kubelet
fi
