#!/usr/bin/env bash
# Module 3: Inspect rollout/replica/pod health, stream logs across replicas,
# demonstrate imperative scaling, and apply HorizontalPodAutoscaler (autoscaling/v2).
#
# Usage:
#   NAMESPACE=prod-app ./scripts/03-inspect-and-scale.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd kubectl

TARGET_REPLICAS="${TARGET_REPLICAS:-5}"

# 1. Snapshot current workloads, ReplicaSets, PDBs, and Service endpoints
log_info "Checking deployments, ReplicaSets, pods, PDB, and endpoints in namespace '${NAMESPACE}'..."
kubectl get deployments,rs,pods,pdb,svc,endpoints -n "${NAMESPACE}" -o wide

# 2. Inspect deployment conditions, rollout strategy, and recent controller events
log_info "Describing deployment '${APP_NAME}'..."
kubectl describe deployment "${APP_NAME}" -n "${NAMESPACE}"

# 3. Tail logs across all pods matching label app=<APP_NAME> (--prefix tags pod names)
log_info "Streaming recent logs across all '${APP_NAME}' replicas..."
kubectl logs -n "${NAMESPACE}" -l "app=${APP_NAME}" --tail=20 --prefix=true || true

# 4. Imperatively scale replicas and wait until all new pods pass readiness checks
log_info "Demonstrating imperative scale to ${TARGET_REPLICAS} replicas..."
kubectl scale deployment "${APP_NAME}" -n "${NAMESPACE}" --replicas="${TARGET_REPLICAS}"
kubectl rollout status deployment "${APP_NAME}" -n "${NAMESPACE}" --timeout=120s

# 5. Apply declarative HPA (autoscaling/v2) so Kubernetes manages replica count automatically
log_info "Applying declarative HorizontalPodAutoscaler (autoscaling/v2)..."
kubectl apply -f "${REPO_ROOT}/manifests/03-ha-prod/hpa.yaml"
kubectl get hpa -n "${NAMESPACE}"
