# GKE Production Cluster & Application Lifecycle — Functional Specification

## 1. Purpose & High-Level Constraints
Build an end-to-end, reproducible **Google Kubernetes Engine (GKE) Production Operations Lab** using `gcloud` CLI automation scripts and Kubernetes YAML manifests. The repository must cover the complete lifecycle of provisioning a production-grade GKE cluster, hardening application deployments, troubleshooting misconfigurations, and executing zero-downtime production rollouts.

- **Target Platform & Tooling:**
  - Google Cloud CLI (`gcloud`) for GKE cluster and node-pool lifecycle management.
  - Kubernetes CLI (`kubectl`) and declarative YAML manifests (`apps/v1`, `v1`, `policy/v1`, `autoscaling/v2`).
  - POSIX-compliant Bash scripts (`#!/usr/bin/env bash`, `set -euo pipefail`) parameterized via environment variables (with sensible defaults) so no GCP Project IDs, cluster names, or secrets are hardcoded.
- **Cost & Local Validation Constraints:**
  - Must include a clean teardown script so live GKE resources can be deleted immediately after testing to prevent idle GCP billing.
  - All Kubernetes manifests and shell scripts must support offline syntax/schema validation (`kubectl apply --dry-run=client`, `shellcheck` / `bash -n`, or local `kind`/`minikube` execution) so the project can be verified locally without an active GCP cluster.
- **Agent Autonomy:**
  - Directory structure, helper scripts, sample container image choices (e.g., lightweight `nginx` or `hashicorp/http-echo` / `kennethreitz/httpbin` images that support custom ports, health endpoints, and environment variables), and implementation order are left to the coding agent (Antigravity) to organize cleanly.

---

## 2. Module 1: GKE Cluster Provisioning & Autoscaling (`gcloud`)

### 2.1 Base Cluster & Custom Autoscaling Node Pool
1. **Cluster Creation Script:**
   - Provisions a GKE Standard cluster via `gcloud container clusters create` with configurable variables (`PROJECT_ID`, `REGION`/`ZONE`, `CLUSTER_NAME`, `MACHINE_TYPE`, `MIN_NODES`, `MAX_NODES`).
   - Configures an autoscaling node pool (`--enable-autoscaling`, `--min-nodes`, `--max-nodes`), node auto-repair (`--enable-autorepair`), and node auto-upgrade (`--enable-autoupgrade`).
   - Supports adding a dedicated custom workload node pool (`gcloud container node-pools create`) with node labels/taints and autoscaling bounds (`--min-nodes` / `--max-nodes`).
2. **Production Add-Ons & Observability:**
   - Explicitly configures cluster add-ons and telemetry:
     - HTTP Load Balancing (`HttpLoadBalancing`)
     - Horizontal Pod Autoscaling (`HorizontalPodAutoscaling`)
     - System and workload logging/monitoring (`--logging=SYSTEM,WORKLOAD`, `--monitoring=SYSTEM,WORKLOAD`)
   - Fetches cluster credentials automatically via `gcloud container clusters get-credentials` and verifies node readiness (`kubectl get nodes -o wide`).
3. **Teardown Script:**
   - Cleanly deletes the GKE cluster (`gcloud container clusters delete --quiet`) and verifies no orphaned load balancers or disks remain.

---

## 3. Module 2: Production-Hardened Application Deployment (`kubectl` & YAML)

### 3.1 Environment Variable Injection (Single & Multi-Variable)
1. **Single Environment Variables:**
   - Demonstrates direct `env` key-value injection (`APP_ENV`, `LOG_LEVEL`) inside the container spec.
2. **Multiple Environment Variables:**
   - Demonstrates externalized configuration via a `ConfigMap` loaded in bulk using `envFrom` (`configMapRef`) alongside selective `valueFrom.configMapKeyRef` entries.

### 3.2 Resource Requests & Limits
- Every container in the production manifest must define explicit CPU and memory `resources.requests` (for scheduler placement) and `resources.limits` (to prevent noisy-neighbor CPU throttling and unbounded memory consumption / node OOMs).

### 3.3 Readiness Probe Debugging Lab
- Provide a dedicated **broken manifest** + **remediation workflow** reproducing a real `readinessProbe` misconfiguration:
  - Example scenario: Pod status shows `Running`, but `READY` stays `0/N` and the `Service` has zero active endpoints because the `readinessProbe` points to the wrong HTTP path (e.g., `/healthz` instead of `/`) or wrong container port.
  - Include step-by-step diagnostic commands (`kubectl get pods`, `kubectl describe pod`, `kubectl get endpoints`) and the corrected manifest showing endpoints populating once fixed.

### 3.4 High-Availability (HA) Production Deployment Manifest
- Combine all best practices into a complete production manifest set:
  - Multi-replica `Deployment` (`replicas: 3`).
  - `RollingUpdate` strategy configured for zero downtime (`maxUnavailable: 0`, `maxSurge: 1`).
  - Distinct `readinessProbe` (controls traffic routing) and `livenessProbe` (controls container restarts) with calibrated `initialDelaySeconds`, `periodSeconds`, `timeoutSeconds`, and `failureThreshold`.
  - `podAntiAffinity` (`preferredDuringSchedulingIgnoredDuringExecution`) spreading pods across distinct Kubernetes nodes (`kubernetes.io/hostname`).
  - A `PodDisruptionBudget` (`policy/v1`, `minAvailable: 2`) protecting availability during voluntary node drains or cluster upgrades.
  - A `Service` (`ClusterIP` or `LoadBalancer`) routing traffic cleanly to ready pods.

---

## 4. Module 3: Production Operations, Scaling & Zero-Downtime Rollouts

### 4.1 Status Inspection & Telemetry
- Scripted or documented commands covering:
  - Checking rollout, replica, and pod states (`kubectl get deployments,pods,rs -o wide`, `kubectl describe deployment`).
  - Streaming and filtering container logs across multiple replicas (`kubectl logs -l app=<name> --tail=50`, `--previous` for crashed containers).

### 4.2 Scaling & Horizontal Pod Autoscaler (HPA)
- Manual imperative scaling (`kubectl scale deployment <name> --replicas=5`) and declarative `HorizontalPodAutoscaler` (`autoscaling/v2`) targeting CPU utilization.

### 4.3 Zero-Downtime Rolling Update & Rollback
- Provide a v2 application manifest (updating the container image tag and/or `APP_VERSION` environment variable) and an automated rollout script that:
  1. Runs a background HTTP availability check loop against the Service endpoint during deployment to verify zero dropped requests.
  2. Applies the v2 update and monitors progress with `kubectl rollout status deployment/<name> --timeout=120s`.
  3. Inspects revision history (`kubectl rollout history`) and demonstrates safe rollback (`kubectl rollout undo deployment/<name>`).

---

## 5. Verification & Acceptance Criteria
- All shell scripts pass `bash -n` syntax validation and include clear usage/variable headers.
- All YAML manifests pass `kubectl apply --dry-run=client` validation (and deploy cleanly on a local cluster if available).
- `README.md` documents the end-to-end execution order from cluster creation through zero-downtime rollout and cluster teardown.