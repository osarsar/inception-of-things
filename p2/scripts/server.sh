#!/usr/bin/env bash
# Install K3s in server mode, then deploy the 3 apps and the Ingress.
# Env (from Vagrantfile): NODE_IP
set -euo pipefail

IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2}')

# Traefik (the Ingress controller bundled with K3s) is kept: Part 2 needs it.
curl -sfL https://get.k3s.io | \
    INSTALL_K3S_EXEC="server \
        --node-ip=$NODE_IP \
        --flannel-iface=$IFACE \
        --write-kubeconfig-mode=644 \
        --disable=metrics-server" \
    sh -

KUBECTL=/usr/local/bin/kubectl
NODE_NAME=$(hostname | tr '[:upper:]' '[:lower:]')
until $KUBECTL get node "$NODE_NAME" 2>/dev/null | grep -q ' Ready'; do
    sleep 10
done

# Deploy the applications and the Ingress (copied by the file provisioner).
mkdir -p /home/vagrant/confs
cp /tmp/confs/*.yaml /home/vagrant/confs/
chown -R vagrant:vagrant /home/vagrant/confs
$KUBECTL apply -f /home/vagrant/confs/

$KUBECTL rollout status deployment/app-one   --timeout=600s
$KUBECTL rollout status deployment/app-two   --timeout=600s
$KUBECTL rollout status deployment/app-three --timeout=600s

# Wait for Traefik (installed by K3s through a Helm job, may retry a few times)
# so that the Ingress actually answers on port 80 when provisioning ends.
until $KUBECTL -n kube-system get deployment traefik >/dev/null 2>&1; do
    sleep 10
done
$KUBECTL -n kube-system rollout status deployment/traefik --timeout=600s
until curl -s -o /dev/null "http://$NODE_IP/"; do
    sleep 5
done
echo "K3s server ready on $NODE_IP ($IFACE) with app-one, app-two (x3), app-three"
