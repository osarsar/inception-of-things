#!/usr/bin/env bash
# Install K3s in agent (worker) mode and join the server.
# Env (from Vagrantfile): NODE_IP, SERVER_IP, K3S_TOKEN
set -euo pipefail

IFACE=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2}')

# Wait for the server API to answer before joining.
until curl -sk "https://$SERVER_IP:6443/ping" >/dev/null; do
    sleep 2
done

curl -sfL https://get.k3s.io | \
    K3S_URL="https://$SERVER_IP:6443" \
    K3S_TOKEN="$K3S_TOKEN" \
    INSTALL_K3S_EXEC="agent \
        --node-ip=$NODE_IP \
        --flannel-iface=$IFACE" \
    sh -

echo "K3s agent joined $SERVER_IP from $NODE_IP ($IFACE)"
