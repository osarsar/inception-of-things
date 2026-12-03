#!/usr/bin/env bash
# Install everything the bonus needs on the virtual machine:
#   Docker, kubectl, k3d (as in part 3) + git.
# Run it once, as a user with sudo rights:  ./scripts/install.sh
set -euo pipefail

need() { ! command -v "$1" >/dev/null 2>&1; }

if need git; then
    if command -v apt-get >/dev/null; then
        sudo apt-get update -qq && sudo apt-get install -y -qq git
    else
        sudo dnf install -y -q git
    fi
fi

if need docker; then
    # Official script; on a Fedora release not yet supported by Docker,
    # fall back to Fedora's own package (moby-engine).
    curl -fsSL https://get.docker.com | sudo sh \
        || sudo dnf install -y moby-engine
    sudo systemctl enable --now docker
    sudo usermod -aG docker "$USER"
    echo ">> Docker installed. Log out and back in (or run 'newgrp docker')"
    echo ">> so that '$USER' can use docker without sudo."
fi

if need kubectl; then
    KVER=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
    curl -fsSLo /tmp/kubectl "https://dl.k8s.io/release/${KVER}/bin/linux/amd64/kubectl"
    sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl
    rm -f /tmp/kubectl
fi

if need k3d; then
    curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
fi

git --version
docker --version
kubectl version --client
k3d version
