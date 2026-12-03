#!/usr/bin/env bash
# Bonus: part 3 with a LOCAL GitLab instead of GitHub.
#   1. K3d cluster + namespaces gitlab, argocd, dev
#   2. GitLab (namespace gitlab) + Argo CD (namespace argocd)
#   3. Create the "osarsar-iot-playground" project in GitLab and push v1
#   4. Argo CD Application -> local GitLab repo -> namespace dev
# Run p3/scripts/clean.sh first if the part 3 cluster is still running.
set -euo pipefail

CLUSTER=iot-bonus
PROJECT=osarsar-iot-playground
GITLAB_URL=http://localhost:8181
DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$HOME/.iot-bonus"
mkdir -p "$WORK"

# ---------------------------------------------------------------- cluster
# A single node keeps memory for GitLab; Traefik and metrics-server are
# not needed here (apps are exposed with LoadBalancer Services).
if ! k3d cluster list "$CLUSTER" >/dev/null 2>&1; then
    k3d cluster create "$CLUSTER" \
        --servers 1 --agents 0 \
        --k3s-arg "--disable=traefik@server:0" \
        --k3s-arg "--disable=metrics-server@server:0" \
        --port "8888:8888@loadbalancer" \
        --port "8181:8181@loadbalancer" \
        --wait
fi
kubectl config use-context "k3d-$CLUSTER"


for ns in gitlab argocd dev; do
    kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
done

# ----------------------------------------------------------------- gitlab
# Root password: generated once, kept in a Secret (and in $WORK).
if [ ! -f "$WORK/root-password" ]; then
    head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20 > "$WORK/root-password"
fi
ROOT_PASSWORD=$(cat "$WORK/root-password")
kubectl -n gitlab create secret generic gitlab-root \
    --from-literal=password="$ROOT_PASSWORD" \
    --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$DIR/confs/gitlab.yaml"

# ----------------------------------------------------------------- argocd
kubectl apply -n argocd --server-side --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
# Not needed here (no SSO, no notifications, no ApplicationSets): save RAM.
kubectl -n argocd scale deployment argocd-dex-server \
    argocd-notifications-controller argocd-applicationset-controller --replicas=0

echo ">> Waiting for GitLab (first start: image download + setup, 10-30 min)..."
SECONDS=0
# Ready = the latest GitLab pod is rolled out (not an old one still running
# after a config change) AND it answers its readiness check.
until kubectl -n gitlab rollout status deployment/gitlab --timeout=5s >/dev/null 2>&1 \
        && curl -sf "$GITLAB_URL/-/readiness" >/dev/null; do
    if [ "$SECONDS" -gt 3600 ]; then
        echo "GitLab is still not ready after 1 hour:" >&2
        kubectl -n gitlab get pods >&2
        exit 1
    fi
    printf '\r   %d min - %s   ' $((SECONDS / 60)) \
        "$(kubectl -n gitlab get pods -l app=gitlab --no-headers 2>/dev/null | awk '{print $3}')"
    sleep 15
done
echo
echo ">> GitLab is ready."
kubectl -n argocd rollout status deployment/argocd-server --timeout=600s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=600s

# ------------------------------------------------- gitlab project + push v1
# Personal access token for "root", created with the GitLab Rails console.
# A saved token is reused only if this GitLab still accepts it.
api() { curl -sf -H "PRIVATE-TOKEN: $TOKEN" "$@"; }
TOKEN=$(cat "$WORK/token" 2>/dev/null || true)
if [ -z "$TOKEN" ] || ! api "$GITLAB_URL/api/v4/user" >/dev/null; then
    TOKEN="iot-$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 16)"
    kubectl -n gitlab exec deploy/gitlab -- gitlab-rails runner "
        t = User.find_by_username('root').personal_access_tokens.create!(
              name: 'iot-setup', scopes: ['api', 'write_repository'],
              expires_at: 30.days.from_now)
        t.set_token('$TOKEN'); t.save!"
    echo "$TOKEN" > "$WORK/token"
fi

# Create the public project if needed.
if ! api "$GITLAB_URL/api/v4/projects/root%2F$PROJECT" >/dev/null; then
    api -X POST "$GITLAB_URL/api/v4/projects" \
        --data "name=$PROJECT&visibility=public&initialize_with_readme=false" >/dev/null
fi

# Push v1 if the repository is still empty (also retried on a rerun).
if ! api "$GITLAB_URL/api/v4/projects/root%2F$PROJECT/repository/branches/main" >/dev/null; then
    rm -rf "$WORK/$PROJECT"
    mkdir -p "$WORK/$PROJECT"
    cp -r "$DIR/confs/app/manifests" "$WORK/$PROJECT/"
    git -C "$WORK/$PROJECT" init -q -b main
    git -C "$WORK/$PROJECT" add .
    git -C "$WORK/$PROJECT" -c user.name=root -c user.email=root@localhost \
        commit -q -m "Deploy wil42/playground v1"
    git -C "$WORK/$PROJECT" push -q \
        "http://root:$TOKEN@localhost:8181/root/$PROJECT.git" main
fi

# ----------------------------------------------------- argocd application
kubectl apply -f "$DIR/confs/application.yaml"

echo
echo "GitLab      : $GITLAB_URL   (user: root, password: $ROOT_PASSWORD)"
echo "Repository  : $GITLAB_URL/root/$PROJECT"
echo "Argo CD     : kubectl -n argocd port-forward svc/argocd-server 8080:443"
echo "              https://localhost:8080  (user: admin, password below)"
kubectl -n argocd get secret argocd-initial-admin-secret \
    -o jsonpath='{.data.password}' | base64 -d; echo
echo "App         : curl http://localhost:8888/"
