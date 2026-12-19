#!/usr/bin/env bash
# Module 1: Add a dedicated custom autoscaling node pool with workload labels
# and optional scheduling taints to isolate production workloads.
#
# Usage:
#   export PROJECT_ID="my-gcp-project"
#   export ZONE="us-central1-a"
#   export CLUSTER_NAME="gke-prod-lab"
#   ./scripts/02-add-nodepool.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd gcloud
require_cmd kubectl
require_project_id

# Optional scheduling taint (e.g., "workload=app:NoSchedule") to repel unrelated pods
NODE_TAINTS="${NODE_TAINTS:-}"

log_info "Creating custom node pool '${WORKLOAD_POOL_NAME}' in cluster '${CLUSTER_NAME}'..."

# Build gcloud arguments as an array to handle optional taints safely
CREATE_ARGS=(
  container node-pools create "${WORKLOAD_POOL_NAME}"
  --project="${PROJECT_ID}"
  --cluster="${CLUSTER_NAME}"
  --zone="${ZONE}"
  --machine-type="${WORKLOAD_MACHINE_TYPE}"
  --disk-type="${WORKLOAD_DISK_TYPE}"
  --disk-size="${WORKLOAD_DISK_SIZE}"
  --num-nodes="${WORKLOAD_MIN_NODES}"
  --enable-autoscaling
  --min-nodes="${WORKLOAD_MIN_NODES}"
  --max-nodes="${WORKLOAD_MAX_NODES}"
  --enable-autorepair
  --enable-autoupgrade
  --node-labels="workload=app,tier=production"
)

# Append --node-taints only when explicitly configured by the caller
if [[ -n "${NODE_TAINTS}" ]]; then
  CREATE_ARGS+=(--node-taints="${NODE_TAINTS}")
fi

gcloud "${CREATE_ARGS[@]}"

# Verify the new node pool is registered and labels appear on Kubernetes Node objects
log_info "Listing node pools and node labels..."
gcloud container node-pools list \
  --project="${PROJECT_ID}" \
  --cluster="${CLUSTER_NAME}" \
  --zone="${ZONE}"

kubectl get nodes --show-labels -o wide
