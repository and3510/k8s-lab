<h1 align="center">☸️ k8s-lab</h1>

<div align="center">

[![ci](https://github.com/and3510/k8s-lab/actions/workflows/ci.yml/badge.svg?event=pull_request)](https://github.com/and3510/k8s-lab/actions/workflows/ci.yml)
![Kubernetes](https://img.shields.io/badge/kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Vagrant](https://img.shields.io/badge/vagrant-1868F2?logo=vagrant&logoColor=white)
![Go](https://img.shields.io/badge/go-00ADD8?logo=go&logoColor=white)

</div>

Laboratório de estudos de **Kubernetes** que roda **inteiro dentro de VMs**: um cluster **kubeadm** de verdade (Vagrant com libvirt/KVM ou VirtualBox) e manifests que mostram, com um app Go próprio, os recursos mais usados no dia a dia.

No seu computador não é preciso instalar Kubernetes, `kubectl` nem Docker (se quiser usar `kubectl` e `helm` locais, veja a [seção 1](#kubectl-e-helm-no-seu-computador-opcional)). Dentro das VMs, quem roda os containers é o **containerd**.

## O que tem aqui

```
.
├── vagrant/                 # cluster kubeadm: 1 control-plane + 1 worker (ajustável)
├── app/                     # goserver: código Go do app usado nos manifests
├── scripts/                 # instalação de Helm, monitoramento, Argo CD e backup do etcd
├── monitoring/              # values do kube-prometheus-stack
├── k8s/
│   ├── basics/              # Pod e ReplicaSet, para comparar com o Deployment
│   ├── app/                 # Deployment + Service + ConfigMaps + Secret + HPA (kustomize)
│   ├── storage/             # PersistentVolume (hostPath) e PersistentVolumeClaim
│   ├── mysql/               # StatefulSet + Service headless + Secret (kustomize)
│   ├── ingress/             # Ingress com TLS do Let's Encrypt (cert-manager)
│   ├── rbac/                # ServiceAccount, Role e RoleBinding
│   ├── network-policy/      # isolamento de rede entre pods
│   ├── jobs/                # Job e CronJob
│   ├── daemonset/           # um pod por nó
│   ├── quotas/              # ResourceQuota e LimitRange
│   ├── scheduling/          # anti-affinity e PodDisruptionBudget
│   ├── argocd/              # Application para GitOps
│   └── addons/              # metrics-server, ingress-nginx e kube-network-policies
└── examples/
    └── ingress-tls-local/   # Ingress HTTPS em domínio .local com certificado autoassinado
```

## 1. Subindo o cluster

No seu computador: Vagrant, `rsync` e um hypervisor, que pode ser libvirt/KVM (com o plugin `vagrant-libvirt`) ou VirtualBox. O Vagrant cria sozinho as chaves SSH das VMs. O computador precisa ser x86_64 (amd64).

No libvirt, seu usuário precisa acessar o serviço do sistema. Teste com `virsh -c qemu:///system list`; se for negado, rode `sudo usermod -aG libvirt $USER` e reinicie a sessão.

 O padrão é o mínimo: 2 VMs e 3,5 GB de RAM no total.

```bash
cd vagrant
vagrant up                      # master-1 (192.168.56.11) e worker-1 (192.168.56.21)
vagrant ssh master-1
```

**Daqui em diante, todos os comandos rodam dentro da `master-1`**, onde há uma cópia do repositório em `/k8s-lab`:

```bash
cd /k8s-lab
kubectl get nodes -o wide
```

| No seu computador, em `vagrant/` | Efeito |
|---|---|
| `vagrant rsync master-1` | envia para a VM os arquivos que você mudou |
| `vagrant halt` | desliga as VMs e libera a memória |
| `vagrant up` | liga de novo |
| `vagrant destroy -f` | apaga o cluster inteiro |

Para um laboratório maior, exporte as variáveis **antes** do `vagrant up` e mantenha-as nos comandos seguintes (`halt`, `destroy`...), senão o Vagrant volta ao padrão:

| Variável | Padrão | Quando aumentar |
|---|---|---|
| `WORKERS` | `1` | `2` para manutenção e queda de nó (seções 6 e 9) |
| `WORKER_MEM` | `1536` MB | `4096` para Grafana ou Argo CD (seções 7 e 8) |
| `MASTER_MEM` | `2048` MB | não precisa |

O que os scripts fazem:

- [`common.sh`](vagrant/common.sh): módulos do kernel e sysctl de rede, containerd oficial com cgroup `systemd`, swap desligada, kubeadm/kubelet/kubectl travados na versão `K8S_VERSION` (padrão `v1.36`) e `--node-ip` na rede privada.
- [`master.sh`](vagrant/master.sh): `kubeadm init`, kubeconfig, CNI flannel na rede privada e StorageClass padrão (`local-path`).
- [`worker.sh`](vagrant/worker.sh): espera a API do master e entra no cluster.

> O token de join é sorteado no primeiro uso e fica em `vagrant/.vagrant/`, fora do git.

### kubectl e helm no seu computador (opcional)

Se você tem `kubectl` e `helm` instalados no seu computador, dá para usar o cluster sem entrar na VM. A cada `vagrant up` da `master-1`, o Vagrantfile copia o kubeconfig do cluster para `vagrant/.vagrant/kubeconfig`, fora do git. Basta apontar para ele, a partir da raiz do repositório:

```bash
export KUBECONFIG="$PWD/vagrant/.vagrant/kubeconfig"
kubectl get nodes -o wide
helm list -A
```

Os comandos das próximas seções e os scripts de `scripts/` funcionam iguais daqui, exceto o `instala-helm.sh`, que só serve para a VM. Depois de um `vagrant destroy`, o próximo `vagrant up` gera certificados novos e substitui o arquivo.

> Esse kubeconfig é de administrador do cluster: não o copie para o repositório. Se o `kubectl` não conectar, confira se o computador tem um IP na rede do laboratório com `ip -br a | grep 192.168.56`.

## 2. Addons

```bash
kubectl apply -f k8s/addons/metrics-server.yaml         # HPA e kubectl top
kubectl apply -f k8s/addons/ingress-nginx.yaml          # ingress controller (Service NodePort)
kubectl apply -f k8s/addons/kube-network-policies.yaml  # faz as NetworkPolicies valerem
```

O metrics-server vem com `--kubelet-insecure-tls`, adequado para laboratório (os kubelets usam certificado autoassinado).

## 3. Aplicação

```bash
kubectl apply -k k8s/app
kubectl get pods -w             # Ready só depois de ~10s: é a readinessProbe
```

No navegador do seu computador:

- `http://192.168.56.11:30007/`: variáveis vindas do ConfigMap
- `http://192.168.56.11:30007/configmap`: ConfigMap montado como arquivo
- `http://192.168.56.11:30007/secret`: variáveis vindas do Secret

Para ver o HPA escalando, gere carga e acompanhe em outro terminal:

```bash
kubectl run -it --rm carga --image=busybox:1.36 --restart=Never -- \
  sh -c "while true; do wget -q -O- http://goserver-service:9005/ >/dev/null; done"
kubectl get hpa goserver-hpa -w
```

Os manifests usam `ghcr.io/and3510/hello-go:v8.0`, gerada pelo [GitHub Actions](.github/workflows/imagem.yml) a partir de `app/` com o [ko](https://ko.build), sem Docker. Em um fork, publique a sua e deixe o pacote público no GitHub.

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
3. **Domínio local** (`www.example.com.local`, certificado autoassinado): `kubectl apply -f examples/ingress-tls-local/` e aponte o domínio para `192.168.56.11` no `/etc/hosts`.

## 6. Mais recursos do Kubernetes

**RBAC**: a mesma pergunta com duas respostas, conforme a permissão.

```bash
kubectl apply -f k8s/rbac/
kubectl auth can-i list pods   -n rbac-lab --as=system:serviceaccount:rbac-lab:leitor   # yes
kubectl auth can-i delete pods -n rbac-lab --as=system:serviceaccount:rbac-lab:leitor   # no
```

**NetworkPolicy** (precisa do addon da seção 2): só pods com o label certo acessam o `web`.

```bash
kubectl apply -f k8s/network-policy/
kubectl -n netpol-lab run bloqueado --rm -it --restart=Never --image=busybox:1.36 -- \
  wget -qO- -T 5 http://web            # timeout
kubectl -n netpol-lab run liberado --rm -it --restart=Never --image=busybox:1.36 \
  --labels=acesso=liberado -- wget -qO- -T 5 http://web      # página do nginx
```

**Job, CronJob e DaemonSet**

```bash
kubectl apply -f k8s/jobs/ -f k8s/daemonset/
kubectl get jobs,cronjobs
kubectl get pods -l app=info-do-no -o wide      # um por nó
```

**Quotas**: a quota permite 3 pods, então o Deployment fica em 3 de 5.

```bash
kubectl apply -f k8s/quotas/
kubectl -n quota-lab create deployment teste --image=nginx:1.27 --replicas=5
kubectl -n quota-lab describe resourcequota limite-total
```

**Manutenção de nó** (precisa de `WORKERS=2`; com um só worker o `drain` fica travado): o PodDisruptionBudget mantém ao menos uma réplica no ar.

```bash
kubectl apply -f k8s/scheduling/
kubectl drain worker-1 --ignore-daemonsets --delete-emptydir-data
kubectl get pods -l app=web-distribuido -o wide
kubectl uncordon worker-1
```

O `drain` também remove os outros pods do nó. Pods avulsos, sem Deployment, fazem o comando parar.

## 7. Helm, Prometheus e Grafana (opcional, `WORKER_MEM=4096`)

```bash
./scripts/instala-helm.sh
./scripts/instala-monitoramento.sh      # Grafana em http://192.168.56.11:30030
```

## 8. GitOps com Argo CD (opcional, `WORKER_MEM=4096`)

```bash
./scripts/instala-argocd.sh             # https://192.168.56.11:30443
kubectl apply -f k8s/argocd/application.yaml
```

A partir daí o Argo CD aplica o que estiver em `k8s/app` na `main` e desfaz mudanças feitas à mão.

## 9. Operação do cluster

- **Backup do etcd**: `./scripts/backup-etcd.sh` grava um snapshot em `/var/backups/etcd`, dentro da VM. O arquivo contém os Secrets do cluster. Restauração: [documentação oficial](https://kubernetes.io/docs/tasks/administer-cluster/configure-upgrade-etcd/#restoring-an-etcd-cluster).
- **Upgrade de versão**: crie o cluster com `K8S_VERSION=v1.35 vagrant up` e siga o [guia do kubeadm](https://kubernetes.io/docs/tasks/administer-cluster/kubeadm/kubeadm-upgrade/) até a 1.36.
- **Queda de nó** (precisa de `WORKERS=2`): `vagrant halt worker-1` no seu computador e `kubectl get nodes,pods -o wide -w` na `master-1`. Os pods levam cerca de 5 minutos para serem recriados em outro nó.

## Limites do laboratório

Há um só control-plane, então não existe alta disponibilidade. Service do tipo `LoadBalancer` fica em `pending`, o storage é local a cada nó e o HPA cria pods, não nós novos.

## Validação contínua

O [CI](.github/workflows/ci.yml) roda em cada pull request:

- `gofmt`, `go vet`, testes do app e geração da imagem, sem publicar
- [kubeconform](https://github.com/yannh/kubeconform) em todos os manifests (APIs válidas para o Kubernetes atual)
- `shellcheck` nos scripts

Depois do merge, se `app/` mudou, o workflow [imagem](.github/workflows/imagem.yml) repete os testes e publica a imagem. Uma versão já publicada nunca é sobrescrita: para lançar outra, aumente `TAG` no workflow e a versão nos manifests.

## Para ir além

- Kubernetes em nuvem gerenciada: [EKS](https://docs.aws.amazon.com/eks/latest/userguide/what-is-eks.html), [GKE](https://cloud.google.com/kubernetes-engine/docs), [AKS](https://learn.microsoft.com/en-us/azure/aks/)
- Clusters em produção com Ansible: [Kubespray](https://github.com/kubernetes-sigs/kubespray), ou o meu [ansible-lab](https://github.com/and3510/ansible-lab) com k3s
- Deploy: [Helm](https://helm.sh/docs/), [Kustomize](https://kubectl.docs.kubernetes.io/references/kustomize/), [Argo CD](https://argo-cd.readthedocs.io/en/stable/)
