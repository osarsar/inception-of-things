#!/usr/bin/env bash
# Setup shared by both machines.
set -euo pipefail

# K3s manages its own iptables rules; firewalld conflicts with them.
if systemctl is-active --quiet firewalld; then
    systemctl disable --now firewalld
fi

# Convenience for the vagrant user: "k" = kubectl.
cat > /etc/profile.d/k3s.sh <<'EOF'
export PATH="$PATH:/usr/local/bin"
alias k=kubectl
EOF
