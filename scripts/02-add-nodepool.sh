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

NODE_TAINTS="${NODE_TAINTS:-}"

log_info "Creating custom node pool '${WORKLOAD_POOL_NAME}' in cluster '${CLUSTER_NAME}'..."

CREATE_ARGS=(
  container node-pools create "${WORKLOAD_POOL_NAME}"
  --project="${PROJECT_ID}"
  --cluster="${CLUSTER_NAME}"
  --zone="${ZONE}"
  --machine-type="${WORKLOAD_MACHINE_TYPE}"
  --num-nodes="${WORKLOAD_MIN_NODES}"
  --enable-autoscaling
  --min-nodes="${WORKLOAD_MIN_NODES}"
  --max-nodes="${WORKLOAD_MAX_NODES}"
  --enable-autorepair
  --enable-autoupgrade
  --node-labels="workload=app,tier=production"
)

if [[ -n "${NODE_TAINTS}" ]]; then
  CREATE_ARGS+=(--node-taints="${NODE_TAINTS}")
fi

gcloud "${CREATE_ARGS[@]}"

log_info "Listing node pools and node labels..."
gcloud container node-pools list \
  --project="${PROJECT_ID}" \
  --cluster="${CLUSTER_NAME}" \
  --zone="${ZONE}"

kubectl get nodes --show-labels -o wide
