#!/usr/bin/env bash
# Install everything Part 3 needs on the (Linux) virtual machine:
#   Docker  - k3d runs K3s nodes as Docker containers
#   kubectl - to talk to the cluster
#   k3d     - creates K3s clusters inside Docker
# Run it once, as a user with sudo rights:  ./scripts/install.sh
set -euo pipefail

need() { ! command -v "$1" >/dev/null 2>&1; }

# Docker (official convenience script: Debian, Ubuntu, Fedora...)
if need docker; then
    curl -fsSL https://get.docker.com | sudo sh
    sudo systemctl enable --now docker
    sudo usermod -aG docker "$USER"
    echo ">> Docker installed. Log out and back in (or run 'newgrp docker')"
    echo ">> so that '$USER' can use docker without sudo."
fi

# kubectl (latest stable release)
if need kubectl; then
    KVER=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
    curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KVER}/bin/linux/amd64/kubectl"
    sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
    rm -f /tmp/kubectl
fi

# k3d (official install script)
if need k3d; then
    curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
fi

docker --version
kubectl version --client
k3d version
