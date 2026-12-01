#!/usr/bin/env bash
# Module 1: Provision a GKE Standard cluster with autoscaling, auto-repair,
# auto-upgrade, HTTP Load Balancing, HPA, and Cloud Logging/Monitoring.
#
# Usage:
#   export PROJECT_ID="my-gcp-project"
#   export ZONE="us-central1-a"
#   export CLUSTER_NAME="gke-prod-lab"
#   ./scripts/01-create-cluster.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd gcloud
require_cmd kubectl
require_project_id

log_info "Provisioning GKE cluster '${CLUSTER_NAME}' in project '${PROJECT_ID}' (zone: '${ZONE}')..."

gcloud container clusters create "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}" \
  --machine-type="${MACHINE_TYPE}" \
  --num-nodes="${INITIAL_NODES}" \
  --enable-autoscaling \
  --min-nodes="${MIN_NODES}" \
  --max-nodes="${MAX_NODES}" \
  --enable-autorepair \
  --enable-autoupgrade \
  --enable-ip-alias \
  --addons=HttpLoadBalancing,HorizontalPodAutoscaling \
  --logging=SYSTEM,WORKLOAD \
  --monitoring=SYSTEM,WORKLOAD \
  --release-channel=regular \
  --labels="env=lab,managed-by=gcloud-script"

log_info "Fetching kubeconfig credentials for '${CLUSTER_NAME}'..."
gcloud container clusters get-credentials "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}"

log_info "Verifying node readiness..."
kubectl get nodes -o wide

log_info "Cluster provisioning complete."
