#!/usr/bin/env bash
# Install K3s in server (controller) mode.
# Env (from Vagrantfile): NODE_IP, K3S_TOKEN
set -euo pipefail

# Interface carrying the private IP (enp0s8, eth1... depending on the distro).
IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2}')

# --node-ip / --flannel-iface: use the private network, not the NAT one
# (every VirtualBox NAT interface has the same 10.0.2.15 address).
# --disable: Part 1 only needs the cluster itself; skipping the bundled
# Traefik ingress and metrics-server keeps the 1 CPU / 1 GB VM responsive.
curl -sfL https://get.k3s.io | \
    K3S_TOKEN="$K3S_TOKEN" \
    INSTALL_K3S_EXEC="server \
        --node-ip=$NODE_IP \
        --flannel-iface=$IFACE \
        --write-kubeconfig-mode=644 \
        --disable=traefik \
        --disable=metrics-server" \
    sh -

# Wait until the node is registered and Ready.
# Kubernetes stores node names in lowercase (osarsarS -> osarsars).
NODE_NAME=$(hostname | tr '[:upper:]' '[:lower:]')
until /usr/local/bin/kubectl get node "$NODE_NAME" 2>/dev/null | grep -q ' Ready'; do
    sleep 10
done
echo "K3s server ready on $NODE_IP ($IFACE)"
