#!/bin/bash
# Espera o master publicar o comando de join e entra no cluster.
set -euo pipefail

for _ in $(seq 1 120); do
  [ -f /vagrant/join-command.sh ] && break
  echo "aguardando /vagrant/join-command.sh..."
  sleep 5
done

bash /vagrant/join-command.sh
