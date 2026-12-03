#!/usr/bin/env bash
# Create the K3d cluster, install Argo CD and hand the "dev" namespace
# over to Argo CD (continuous deployment from the public GitHub repo).
#   ./scripts/setup.sh
set -euo pipefail

CLUSTER=iot
DIR="$(cd "$(dirname "$0")/.." && pwd)"

# 1. Cluster: 1 server + 1 agent, both are Docker containers.
#    Host port 8888 -> k3d load balancer -> the app's LoadBalancer Service.
if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
    k3d cluster create "$CLUSTER" \
        --servers 1 --agents 1 \
        --port "8888:8888@loadbalancer" \
        --wait
fi
kubectl config use-context "k3d-$CLUSTER"

# 2. The two namespaces required by the subject.
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace dev    --dry-run=client -o yaml | kubectl apply -f -

# 3. Argo CD (official manifests, latest stable).
kubectl apply -n argocd --server-side --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd rollout status deployment/argocd-server --timeout=600s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=600s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=600s

# 4. The Argo CD Application: watch the GitHub repo, deploy into "dev".
kubectl apply -f "$DIR/confs/application.yaml"

echo
echo "Argo CD admin password:"
kubectl -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath='{.data.password}' | base64 -d; echo
echo
echo "Argo CD UI : kubectl -n argocd port-forward svc/argocd-server 8080:443"
echo "             then open https://localhost:8080  (user: admin)"
echo "App        : curl http://localhost:8888/"
