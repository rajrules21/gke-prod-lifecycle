#!/usr/bin/env bash
# Offline Testing Helper: Manage a local multi-node `kind` cluster for zero-cost
# verification of HA scheduling (podAntiAffinity), PodDisruptionBudget, probe
# troubleshooting, and rollout scripts before deploying to live GCP (GKE).
#
# Usage:
#   ./scripts/00-local-kind.sh up      # Create cluster, wait for Ready nodes, run validate-local.sh
#   ./scripts/00-local-kind.sh status  # Show nodes and kube-system pods
#   ./scripts/00-local-kind.sh down    # Delete the local kind cluster

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

ACTION="${1:-up}"
KIND_CONFIG="${KIND_CONFIG:-${REPO_ROOT}/kind-cluster.yaml}"

# Convert Git Bash / POSIX paths on Windows (e.g., /d/...) for native Windows `kind.exe`
if command -v cygpath >/dev/null 2>&1; then
  KIND_CONFIG="$(cygpath -w "${KIND_CONFIG}")"
fi

case "${ACTION}" in
  up)
    require_cmd docker
    require_cmd kind
    require_cmd kubectl

    if ! docker info >/dev/null 2>&1; then
      log_err "Docker daemon is not running. Start Docker Desktop and try again."
      exit 1
    fi

    if kind get clusters 2>/dev/null | grep -Fxq "${CLUSTER_NAME}"; then
      log_info "Local kind cluster '${CLUSTER_NAME}' already exists; refreshing context..."
      kubectl config use-context "kind-${CLUSTER_NAME}" >/dev/null
    else
      log_info "Creating 4-node offline kind cluster '${CLUSTER_NAME}' from '${KIND_CONFIG}'..."
      kind create cluster --name "${CLUSTER_NAME}" --config "${KIND_CONFIG}"
    fi

    log_info "Waiting for all nodes (and CNI networking) to become Ready..."
    kubectl wait --for=condition=Ready nodes --all --timeout=180s
    kubectl get nodes -o wide

    log_info "Running local script & manifest validation against the live kind cluster..."
    "${SCRIPT_DIR}/validate-local.sh"
    ;;

  status)
    require_cmd kind
    require_cmd kubectl
    kind get clusters
    kubectl get nodes -o wide
    kubectl get pods -n kube-system
    ;;

  down)
    require_cmd kind
    if kind get clusters 2>/dev/null | grep -Fxq "${CLUSTER_NAME}"; then
      log_info "Deleting offline kind cluster '${CLUSTER_NAME}'..."
      kind delete cluster --name "${CLUSTER_NAME}"
    else
      log_info "Offline kind cluster '${CLUSTER_NAME}' is not running."
    fi
    ;;

  *)
    log_err "Unknown action '${ACTION}'. Use: up | status | down"
    exit 1
    ;;
esac
