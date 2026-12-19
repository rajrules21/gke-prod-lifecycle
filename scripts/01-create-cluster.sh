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

# Resolve script directory so common.sh works regardless of current working directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

# Preflight checks: fail early if tools or GCP project are missing
require_cmd gcloud
require_cmd kubectl
require_project_id

log_info "Provisioning GKE cluster '${CLUSTER_NAME}' in project '${PROJECT_ID}' (zone: '${ZONE}')..."

# Create a VPC-native GKE Standard cluster with:
# - Cluster Autoscaler (--enable-autoscaling)
# - Self-healing nodes & managed upgrades (--enable-autorepair / --enable-autoupgrade)
# - IP aliasing (--enable-ip-alias) for native Pod/Service VPC IP ranges
# - Ingress/HPA controllers and system + workload telemetry
gcloud container clusters create "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}" \
  --machine-type="${MACHINE_TYPE}" \
  --disk-type="${DISK_TYPE}" \
  --disk-size="${DISK_SIZE}" \
  --num-nodes="${INITIAL_NODES}" \
  --enable-autoscaling \
  --min-nodes="${MIN_NODES}" \
  --max-nodes="${MAX_NODES}" \
  --enable-autorepair \
  --enable-autoupgrade \
  --enable-ip-alias \
  --addons=HttpLoadBalancing,HorizontalPodAutoscaling \
  --logging=SYSTEM,WORKLOAD \
  --monitoring=SYSTEM \
  --release-channel=regular \
  --labels="env=lab,managed-by=gcloud-script"

# Configure local kubeconfig so kubectl targets the new cluster immediately
log_info "Fetching kubeconfig credentials for '${CLUSTER_NAME}'..."
gcloud container clusters get-credentials "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}"

# Confirm all worker nodes joined and are in Ready state
log_info "Verifying node readiness..."
kubectl get nodes -o wide

log_info "Cluster provisioning complete."
