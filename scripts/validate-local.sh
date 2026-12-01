#!/usr/bin/env bash
# Offline verification suite:
# 1. Validates Bash syntax across all scripts/*.sh with `bash -n`
# 2. Validates all Kubernetes YAML manifests with `kubectl apply --dry-run=client`

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/common.sh
source "${SCRIPT_DIR}/common.sh"

require_cmd bash
require_cmd kubectl

log_info "Running bash -n syntax checks on all shell scripts..."
while IFS= read -r script_file; do
  bash -n "${script_file}"
  printf '  [OK] %s\n' "${script_file#"${REPO_ROOT}/"}"
done < <(find "${REPO_ROOT}/scripts" -type f -name '*.sh' | sort)

if command -v shellcheck >/dev/null 2>&1; then
  log_info "Running shellcheck..."
  find "${REPO_ROOT}/scripts" -type f -name '*.sh' -exec shellcheck -x {} +
else
  log_warn "shellcheck not installed; skipping optional lint pass."
fi

log_info "Running manifest validation..."
if kubectl cluster-info --request-timeout=3s >/dev/null 2>&1; then
  while IFS= read -r yaml_file; do
    kubectl apply --dry-run=client -f "${yaml_file}" >/dev/null
    printf '  [OK] (kubectl dry-run) %s\n' "${yaml_file#"${REPO_ROOT}/"}"
  done < <(find "${REPO_ROOT}/manifests" -type f \( -name '*.yaml' -o -name '*.yml' \) | sort)
elif command -v kubeconform >/dev/null 2>&1; then
  log_warn "No live Kubernetes cluster reachable; validating schemas with kubeconform."
  kubeconform -summary -strict "${REPO_ROOT}/manifests"
else
  log_warn "No live Kubernetes cluster reachable and kubeconform not installed; running offline YAML & K8s structure validation."
  PY_BIN=""
  for candidate in python3 python; do
    if command -v "${candidate}" >/dev/null 2>&1 && "${candidate}" -c "import yaml" >/dev/null 2>&1; then
      PY_BIN="${candidate}"
      break
    fi
  done
  if [[ -z "${PY_BIN}" ]]; then
    log_err "Neither a live cluster, kubeconform, nor python with PyYAML is available to validate manifests offline."
    exit 1
  fi
  MANIFEST_DIR="${REPO_ROOT}/manifests"
  if command -v cygpath >/dev/null 2>&1; then
    MANIFEST_DIR="$(cygpath -w "${MANIFEST_DIR}")"
  fi
  "${PY_BIN}" - "${MANIFEST_DIR}" <<'PYEOF'
import pathlib, sys, yaml

root = pathlib.Path(sys.argv[1])
valid_apis = {"v1", "apps/v1", "policy/v1", "autoscaling/v2"}
for path in sorted(list(root.rglob("*.yaml")) + list(root.rglob("*.yml"))):
    docs = list(yaml.safe_load_all(path.read_text(encoding="utf-8")))
    assert docs, f"{path}: empty YAML"
    for doc in docs:
        assert isinstance(doc, dict), f"{path}: document is not a mapping"
        for key in ("apiVersion", "kind", "metadata"):
            assert key in doc, f"{path}: missing {key}"
        assert doc["apiVersion"] in valid_apis, f"{path}: unexpected apiVersion {doc['apiVersion']}"
        assert "name" in doc["metadata"], f"{path}: missing metadata.name"
    print(f"  [OK] (offline YAML) {path.relative_to(root.parent)}")
PYEOF
fi

log_info "All local syntax and manifest dry-run checks passed."
