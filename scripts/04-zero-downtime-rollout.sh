#!/usr/bin/env bash
# Module 3: Execute a zero-downtime v1 -> v2 RollingUpdate while continuously
# polling the Service endpoint to verify zero dropped HTTP requests, then
# inspect rollout history and optionally demonstrate rollback.
#
# Usage:
#   NAMESPACE=prod-app PERFORM_ROLLBACK=true ./scripts/04-zero-downtime-rollout.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd kubectl
require_cmd curl

PERFORM_ROLLBACK="${PERFORM_ROLLBACK:-false}"
POLL_INTERVAL_SEC="${POLL_INTERVAL_SEC:-0.5}"
LOCAL_PORT="${LOCAL_PORT:-18080}"
STATS_FILE="$(mktemp)"
PF_PID=""
POLL_PID=""

# Ensure background HTTP poller, port-forward, and temp stats file always clean up on exit
cleanup() {
  if [[ -n "${POLL_PID}" ]] && kill -0 "${POLL_PID}" 2>/dev/null; then
    kill "${POLL_PID}" 2>/dev/null || true
    wait "${POLL_PID}" 2>/dev/null || true
  fi
  if [[ -n "${PF_PID}" ]] && kill -0 "${PF_PID}" 2>/dev/null; then
    kill "${PF_PID}" 2>/dev/null || true
    wait "${PF_PID}" 2>/dev/null || true
  fi
  rm -f "${STATS_FILE}"
}
trap cleanup EXIT

# Prefer the GKE LoadBalancer external IP; fall back to kubectl port-forward locally
resolve_target_url() {
  local lb_ip
  lb_ip="$(kubectl get svc "${APP_NAME}" -n "${NAMESPACE}" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)"
  if [[ -n "${lb_ip}" ]]; then
    echo "http://${lb_ip}"
    return 0
  fi

  # Fallback for ClusterIP or local kind/minikube clusters without external LoadBalancer IP
  log_warn "No LoadBalancer external IP found; starting kubectl port-forward on localhost:${LOCAL_PORT}..." >&2
  kubectl port-forward -n "${NAMESPACE}" "svc/${APP_NAME}" "${LOCAL_PORT}:80" >/dev/null 2>&1 &
  PF_PID=$!
  sleep 2
  echo "http://127.0.0.1:${LOCAL_PORT}"
}

TARGET_URL="$(resolve_target_url)"
log_info "Polling Service endpoint at '${TARGET_URL}/' during rollout..."

# Start continuous background traffic probe to detect any dropped request during v1 -> v2
(
  while true; do
    code="$(curl -sS -m 2 -o /dev/null -w '%{http_code}' "${TARGET_URL}/" || echo "000")"
    body="$(curl -sS -m 2 "${TARGET_URL}/" 2>/dev/null || true)"
    printf '%s %s %s\n' "$(date -u '+%H:%M:%S')" "${code}" "${body}" >> "${STATS_FILE}"
    sleep "${POLL_INTERVAL_SEC}"
  done
) &
POLL_PID=$!

# Capture baseline v1 HTTP 200 responses before applying v2
sleep 2

# Apply updated ConfigMap and v2 Deployment to trigger RollingUpdate (maxUnavailable=0, maxSurge=1)
log_info "Applying v2 ConfigMap and Deployment manifests..."
kubectl apply -f "${REPO_ROOT}/manifests/04-rollout-v2/configmap-app-v2.yaml"
kubectl apply -f "${REPO_ROOT}/manifests/04-rollout-v2/deployment-v2.yaml"

log_info "Monitoring rollout status..."
kubectl rollout status deployment "${APP_NAME}" -n "${NAMESPACE}" --timeout=120s

# Allow post-rollout checks against v2 pods before stopping the poller
sleep 2

kill "${POLL_PID}" 2>/dev/null || true
wait "${POLL_PID}" 2>/dev/null || true
POLL_PID=""

# Fail the script if any single probe returned a non-200 HTTP status
TOTAL_REQS="$(wc -l < "${STATS_FILE}" | tr -d ' ')"
FAILED_REQS="$(awk '$2 != "200" { count++ } END { print count+0 }' "${STATS_FILE}")"

log_info "Rollout HTTP probe summary: total=${TOTAL_REQS}, non-200=${FAILED_REQS}"
if [[ "${FAILED_REQS}" -gt 0 ]]; then
  log_err "Detected ${FAILED_REQS} failed HTTP requests during rolling update!"
  grep -v ' 200 ' "${STATS_FILE}" || true
  exit 1
fi

log_info "Inspecting rollout revision history..."
kubectl rollout history deployment "${APP_NAME}" -n "${NAMESPACE}"

# Optional rollback demonstration restoring revision 1
if [[ "${PERFORM_ROLLBACK}" == "true" ]]; then
  log_info "PERFORM_ROLLBACK=true -> Rolling back '${APP_NAME}' to previous revision..."
  kubectl rollout undo deployment "${APP_NAME}" -n "${NAMESPACE}"
  kubectl rollout status deployment "${APP_NAME}" -n "${NAMESPACE}" --timeout=120s
fi

log_info "Zero-downtime rollout verification succeeded."
