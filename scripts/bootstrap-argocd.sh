#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="${SCRIPT_DIR}/.."
MGMT_CTX="kind-mgmt"

echo "1. Updating Helm dependencies for platform/argocd..."
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null
helm dependency build "${ROOT_DIR}/platform/argocd"

echo "2. Installing ArgoCD onto ${MGMT_CTX}..."
helm upgrade --install argocd "${ROOT_DIR}/platform/argocd" \
  --namespace argocd \
  --create-namespace \
  --kube-context "${MGMT_CTX}" \
  --wait --timeout 5m

echo "3. Registering dev and prod spoke clusters..."
"${SCRIPT_DIR}/register-clusters.sh"

echo "4. Applying ArgoCD Projects and Root App-of-Apps..."
kubectl --context "${MGMT_CTX}" apply -f "${ROOT_DIR}/bootstrap/projects/"
kubectl --context "${MGMT_CTX}" apply -f "${ROOT_DIR}/bootstrap/root-app.yaml"

echo "5. Initial ArgoCD admin password:"
kubectl --context "${MGMT_CTX}" -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
echo ""
echo "ArgoCD UI: http://localhost:8080 (user: admin)"
