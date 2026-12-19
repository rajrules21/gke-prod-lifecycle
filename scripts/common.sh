#!/usr/bin/env bash
# Shared configuration defaults and helper functions for GKE lifecycle scripts.
# All settings can be overridden via environment variables; no secrets or IDs are hardcoded.

# Fail fast on command errors (-e), unset variables (-u), and broken pipes (-o pipefail)
set -euo pipefail

# Core GCP & GKE parameters (overridable via environment variables)
PROJECT_ID="${PROJECT_ID:-}"
REGION="${REGION:-us-central1}"
ZONE="${ZONE:-us-central1-a}"
CLUSTER_NAME="${CLUSTER_NAME:-gke-prod-lab}"

# Default and custom workload node-pool sizing parameters
MACHINE_TYPE="${MACHINE_TYPE:-e2-medium}"
DISK_TYPE="${DISK_TYPE:-pd-standard}"
DISK_SIZE="${DISK_SIZE:-50}"
MIN_NODES="${MIN_NODES:-1}"
MAX_NODES="${MAX_NODES:-4}"
INITIAL_NODES="${INITIAL_NODES:-3}"
WORKLOAD_POOL_NAME="${WORKLOAD_POOL_NAME:-workload-pool}"
WORKLOAD_MACHINE_TYPE="${WORKLOAD_MACHINE_TYPE:-e2-standard-2}"
WORKLOAD_DISK_TYPE="${WORKLOAD_DISK_TYPE:-pd-standard}"
WORKLOAD_DISK_SIZE="${WORKLOAD_DISK_SIZE:-50}"
WORKLOAD_MIN_NODES="${WORKLOAD_MIN_NODES:-1}"
WORKLOAD_MAX_NODES="${WORKLOAD_MAX_NODES:-5}"

# Target Kubernetes namespace and Deployment/Service name
NAMESPACE="${NAMESPACE:-prod-app}"
APP_NAME="${APP_NAME:-gke-web-api}"

# Structured UTC logging helpers for clear terminal and CI output
log_info() {
  printf '[INFO] %s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*"
}

log_warn() {
  printf '[WARN] %s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*" >&2
}

log_err() {
  printf '[ERROR] %s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$*" >&2
}

# Verify a required CLI binary exists before running cloud/cluster commands
require_cmd() {
  local cmd="$1"
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    log_err "Required command '${cmd}' not found in PATH."
    exit 1
  fi
}

# Resolve PROJECT_ID from env var or active gcloud config, exiting if unset
require_project_id() {
  if [[ -z "${PROJECT_ID}" ]]; then
    PROJECT_ID="$(gcloud config get-value project 2>/dev/null || true)"
  fi
  if [[ -z "${PROJECT_ID}" || "${PROJECT_ID}" == "(unset)" ]]; then
    log_err "PROJECT_ID is not set. Export PROJECT_ID=<your-gcp-project-id> or run 'gcloud config set project <id>'."
    exit 1
  fi
}
