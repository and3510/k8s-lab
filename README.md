<h1 align="center">☸️ k8s-lab</h1>

<div align="center">

[![ci](https://github.com/and3510/k8s-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/and3510/k8s-lab/actions/workflows/ci.yml)
![Kubernetes](https://img.shields.io/badge/kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Vagrant](https://img.shields.io/badge/vagrant-1868F2?logo=vagrant&logoColor=white)
![Go](https://img.shields.io/badge/go-00ADD8?logo=go&logoColor=white)

</div>

Laboratório de estudos de **Kubernetes**: um cluster **kubeadm** de verdade em VMs (Vagrant + VirtualBox) e um conjunto de manifests que mostram, com um app Go próprio, os recursos mais usados no dia a dia: Deployment com probes, ConfigMap, Secret, Service, HPA, StatefulSet, PV/PVC e Ingress com TLS via cert-manager.

## O que tem aqui

```
.
├── vagrant/                 # cluster kubeadm: 1 control-plane + 2 workers
├── clusters/kind.yaml       # alternativa leve: cluster kind com 1 control-plane + 3 workers
├── app/                     # goserver: app Go usado nos manifests (+ Dockerfile multi-stage)
├── k8s/
│   ├── basics/              # Pod e ReplicaSet, para comparar com o Deployment
│   ├── app/                 # Deployment + Service + ConfigMaps + Secret + HPA (kustomize)
│   ├── storage/             # PersistentVolume (hostPath) e PersistentVolumeClaim
│   ├── mysql/               # StatefulSet + Service headless + Secret (kustomize)
│   ├── ingress/             # Ingress com TLS do Let's Encrypt (cert-manager)
│   └── addons/              # metrics-server e ingress-nginx
└── examples/
    └── ingress-tls-local/   # Ingress HTTPS em domínio .local com certificado autoassinado
```

| Conceito | Onde ver |
|----------|----------|
| startupProbe, readinessProbe e livenessProbe | [`k8s/app/deployment.yaml`](k8s/app/deployment.yaml) + `/healthz` do [app](app/main.go), que responde 500 nos primeiros 10s |
| Variáveis de ambiente com `envFrom` (ConfigMap e Secret) | [`k8s/app/deployment.yaml`](k8s/app/deployment.yaml), endpoints `/` e `/secret` |
| ConfigMap montado como arquivo | [`k8s/app/configmap-family.yaml`](k8s/app/configmap-family.yaml), endpoint `/configmap` |
| Autoscaling por CPU | [`k8s/app/hpa.yaml`](k8s/app/hpa.yaml) (`autoscaling/v2`) |
| Estado com identidade estável | [`k8s/mysql/`](k8s/mysql) (StatefulSet + Service headless) |
| Ingress + TLS automático | [`k8s/ingress/`](k8s/ingress) e [`examples/ingress-tls-local/`](examples/ingress-tls-local) |

## 1. Subindo o cluster

### Opção A: kubeadm em VMs (Vagrant)

Pré-requisitos: VirtualBox, Vagrant e uma chave em `~/.ssh/id_rsa` (é copiada para as VMs).

```bash
cd vagrant
vagrant up                      # master-1 (172.89.0.11), worker-1 e worker-2
vagrant ssh master-1 -c "kubectl get nodes -o wide"
```

O que os scripts fazem:

- [`common.sh`](vagrant/common.sh): módulos do kernel e sysctl de rede, containerd com cgroup `systemd`, swap desligada (também no `fstab`), kubeadm/kubelet/kubectl travados na versão `K8S_VERSION` (padrão `v1.36`) e `--node-ip` na rede privada.
- [`master.sh`](vagrant/master.sh): `kubeadm init`, kubeconfig para o usuário `vagrant`, CNI flannel com versão fixa e o comando de join em `/vagrant/join-command.sh`.
- [`worker.sh`](vagrant/worker.sh): espera o comando de join e entra no cluster.

> O `join-command.sh` tem o token do cluster e fica fora do git (`.gitignore`).

### Opção B: kind (Kubernetes in Docker)

```bash
kind create cluster --name lab --config clusters/kind.yaml
kubectl get nodes
```

Com minikube também funciona: `minikube start` e siga os mesmos passos abaixo.

## 2. Addons

```bash
kubectl apply -f k8s/addons/metrics-server.yaml   # necessário para o HPA e o kubectl top
kubectl apply -f k8s/addons/ingress-nginx.yaml    # ingress controller (Service NodePort)
```

O metrics-server vem com `--kubelet-insecure-tls`, adequado para laboratório (os kubelets usam certificado autoassinado).

## 3. Aplicação

```bash
kubectl apply -k k8s/app
kubectl get pods -w                                # Ready só depois de ~10s: é a readinessProbe
kubectl port-forward svc/goserver-service 9005:9005

curl localhost:9005/            # Hello, I'm Anderson. I'm 20.      (ConfigMap via env)
curl localhost:9005/configmap   # My Family: ...                    (ConfigMap como arquivo)
curl localhost:9005/secret      # User: and3510. Password: 12345    (Secret via env)
```

Para ver o HPA escalando, gere carga e acompanhe:

```bash
kubectl run -it --rm carga --image=busybox:1.36 --restart=Never -- \
  sh -c "while true; do wget -q -O- http://goserver-service:9005/ >/dev/null; done"
kubectl get hpa goserver-hpa -w
```

### Construindo a imagem

O [Dockerfile](app/Dockerfile) é multi-stage: compila com `golang:1.24-alpine` e gera uma imagem final **distroless**, sem shell e rodando como usuário não-root.

```bash
docker build -t <seu-usuario>/hello-go:v8.0 app/
docker push <seu-usuario>/hello-go:v8.0
# kind: kind load docker-image <seu-usuario>/hello-go:v8.0 --name lab
```

## 4. StatefulSet (MySQL)

```bash
kubectl apply -k k8s/mysql
kubectl get pods,pvc -l app=mysql
kubectl run -it --rm cliente --image=mysql:8.4 --restart=Never -- \
  mysql -h mysql-0.mysql-h -uroot -proot -e "select version();"
```

Cada réplica ganha nome e volume próprios (`mysql-0`, `mysql-volume-mysql-0`) e DNS estável pelo Service headless. Escalar o StatefulSet cria MySQLs **independentes**; replicação de verdade exige configuração extra ou um operator.

## 5. Ingress com TLS

1. Instale o cert-manager: `kubectl apply -f https://github.com/cert-manager/cert-manager/releases/latest/download/cert-manager.yaml`
2. **Domínio público** (Let's Encrypt): troque `goserver.example.com` em [`k8s/ingress/ingress.yaml`](k8s/ingress/ingress.yaml) e aplique `kubectl apply -f k8s/ingress/`.
3. **Domínio local** (`www.example.com.local`, certificado autoassinado): `kubectl apply -f examples/ingress-tls-local/` e aponte o domínio para o IP do nó no `/etc/hosts`.

## Validação contínua

O [CI](.github/workflows/ci.yml) roda a cada push e pull request:

- `gofmt`, `go vet`, build do app e `docker build`
- [kubeconform](https://github.com/yannh/kubeconform) em todos os manifests (APIs válidas para o Kubernetes atual)
- `shellcheck` nos scripts do Vagrant

## Para ir além

- Kubernetes em nuvem gerenciada: [EKS](https://docs.aws.amazon.com/eks/latest/userguide/what-is-eks.html), [GKE](https://cloud.google.com/kubernetes-engine/docs), [AKS](https://learn.microsoft.com/en-us/azure/aks/)
- Clusters em produção com Ansible: [Kubespray](https://github.com/kubernetes-sigs/kubespray), ou o meu [ansible-lab](https://github.com/and3510/ansible-lab) com k3s
- Deploy: [Helm](https://helm.sh/docs/), [Kustomize](https://kubectl.docs.kubernetes.io/references/kustomize/), [Argo CD](https://argo-cd.readthedocs.io/en/stable/)
