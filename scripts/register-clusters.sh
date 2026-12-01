#!/usr/bin/env bash
set -euo pipefail

MGMT_CTX="kind-mgmt"

register_cluster() {
  local cluster_name="$1"
  local env_label="$2"
  local tier_label="$3"
  local ctx="kind-${cluster_name}"
  local server_url="https://${cluster_name}-control-plane:6443"

  echo "Configuring ServiceAccount on '${ctx}'..."
  kubectl --context "${ctx}" apply -f - <<EOF
apiVersion: v1
kind: ServiceAccount
metadata:
  name: argocd-manager
  namespace: kube-system
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: argocd-manager-binding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-admin
subjects:
  - kind: ServiceAccount
    name: argocd-manager
    namespace: kube-system
---
apiVersion: v1
kind: Secret
metadata:
  name: argocd-manager-token
  namespace: kube-system
  annotations:
    kubernetes.io/service-account.name: argocd-manager
type: kubernetes.io/service-account-token
EOF

  echo "Waiting for ServiceAccount token on '${ctx}'..."
  local token=""
  for _ in {1..15}; do
    token="$(kubectl --context "${ctx}" -n kube-system get secret argocd-manager-token -o jsonpath='{.data.token}' | base64 -d || true)"
    if [[ -n "${token}" ]]; then
      break
    fi
    sleep 1
  done

  if [[ -z "${token}" ]]; then
    echo "ERROR: Timed out waiting for argocd-manager token on ${ctx}" >&2
    exit 1
  fi

  local ca_data
  ca_data="$(kubectl --context "${ctx}" config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"

  local config_json
  config_json="$(cat <<JSON
{"bearerToken":"${token}","tlsClientConfig":{"insecure":false,"caData":"${ca_data}"}}
JSON
)"

  echo "Registering '${cluster_name}' in ArgoCD on '${MGMT_CTX}'..."
  kubectl --context "${MGMT_CTX}" apply -f - <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: cluster-${cluster_name}
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: cluster
    env: ${env_label}
    cluster-name: ${cluster_name}
    tier: ${tier_label}
    addons: "enabled"
type: Opaque
stringData:
  name: ${cluster_name}
  server: ${server_url}
  config: '${config_json}'
EOF
}

register_cluster "dev" "dev" "non-prod"
register_cluster "prod" "prod" "prod"

echo "Registered clusters:"
kubectl --context "${MGMT_CTX}" -n argocd get secrets -l argocd.argoproj.io/secret-type=cluster
