#!/usr/bin/env bash
# Module 1: Cost-safe teardown of the GKE cluster and orphan resource check.
#
# Usage:
#   export PROJECT_ID="my-gcp-project"
#   export ZONE="us-central1-a"
#   export CLUSTER_NAME="gke-prod-lab"
#   ./scripts/99-teardown.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd gcloud
require_project_id

# Delete the GKE cluster and all managed node pools non-interactively
log_info "Deleting GKE cluster '${CLUSTER_NAME}' in project '${PROJECT_ID}' (zone: '${ZONE}')..."
gcloud container clusters delete "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}" \
  --quiet

# Audit for LoadBalancer forwarding rules or persistent disks that may survive cluster deletion
log_info "Checking for any potentially orphaned forwarding rules or persistent disks..."
gcloud compute forwarding-rules list --project="${PROJECT_ID}" --filter="region:(${REGION})" || true
gcloud compute disks list --project="${PROJECT_ID}" --filter="zone:(${ZONE})" || true

log_info "Teardown complete. Review the lists above to confirm no billed leftovers remain."
