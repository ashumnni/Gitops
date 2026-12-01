#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLUSTERS_DIR="${SCRIPT_DIR}/../clusters"

for cluster in mgmt dev prod; do
  if kind get clusters | grep -qx "${cluster}"; then
    echo "Cluster '${cluster}' already exists, skipping creation."
  else
    echo "Creating kind cluster '${cluster}'..."
    kind create cluster --config "${CLUSTERS_DIR}/kind-${cluster}.yaml"
  fi
done

echo "Waiting for all nodes to be Ready..."
for ctx in kind-mgmt kind-dev kind-prod; do
  kubectl --context "${ctx}" wait --for=condition=Ready nodes --all --timeout=120s
done

echo "All 3 clusters are up and Ready."
