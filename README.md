# GKE Production Cluster & Application Lifecycle Lab

An end-to-end, hands-on **Google Kubernetes Engine (GKE)** operations repository demonstrating how to provision autoscaling clusters with `gcloud`, harden Kubernetes deployments for high availability, debug readiness probe failures, and perform zero-downtime application rollouts with `kubectl`.

---

## Architecture Overview

### Topology View
![GKE Production Cluster and Application Lifecycle Topology](./docs/architecture-drawio-style.png)

### Detailed Component View
![GKE Production Cluster and Application Lifecycle Architecture](./docs/architecture.png)

---

## Repository Structure

```text
gke-prod-lifecycle/
├── .gitattributes                         # Enforce LF line endings for Bash scripts and manifests
├── .gitignore                             # Ignore local kubeconfig files, logs, screenshots, and OS artifacts
├── README.md                              # Project overview, architecture diagram, and SRE guide
├── kind-cluster.yaml                      # Multi-node kind topology (1 control-plane + 3 workers) for offline proofing
├── spec.md                                # Functional specification across all three modules
├── docs/
│   ├── architecture.png                   # Detailed GKE lifecycle & HA component diagram
│   ├── architecture.svg                   # Editable vector source for the detailed diagram
│   ├── architecture-drawio-style.png      # Topology / icon-flow architecture diagram
│   ├── architecture-drawio-style.svg      # Editable vector source for the topology diagram
│   └── readiness-probe-runbook.md         # Incident triage & remediation runbook for Module 2 lab
├── scripts/
│   ├── common.sh                          # Shared defaults, validation helpers, and logging utilities
│   ├── 00-local-kind.sh                   # Offline helper: create, inspect, or delete local kind cluster
│   ├── 01-create-cluster.sh               # Module 1: Provision GKE cluster, autoscaling pool & add-ons
│   ├── 02-add-nodepool.sh                 # Module 1: Add custom workload node pool (labels & optional taints)
│   ├── 03-inspect-and-scale.sh            # Module 3: Inspect rollout/pods/RS/logs & scale replicas + HPA
│   ├── 04-zero-downtime-rollout.sh        # Module 3: Poll HTTP endpoint during v1 -> v2 rollout + rollback
│   ├── 99-teardown.sh                     # Module 1: Cost-safe cluster deletion & orphan resource check
│   └── validate-local.sh                  # Offline verification: bash -n & manifest validation
└── manifests/
    ├── 01-config/
    │   ├── namespace.yaml                 # Dedicated prod-app namespace
    │   ├── configmap-app.yaml             # Multi-variable ConfigMap (APP_ENV, APP_VERSION, LOG_LEVEL)
    │   ├── nginx-conf-configmap.yaml      # Nginx template serving / (JSON status) and /healthz
    │   └── demo-env-pod.yaml              # Demonstrates direct env, envFrom, and configMapKeyRef
    ├── 02-lab-broken-probe/
    │   ├── service.yaml                   # ClusterIP Service showing empty vs populated Endpoints
    │   ├── deployment-broken.yaml         # Misconfigured readinessProbe (/wrong-healthz -> 0/3 READY)
    │   └── deployment-fixed.yaml          # Remediated readinessProbe (/healthz -> 3/3 READY)
    ├── 03-ha-prod/
    │   ├── service.yaml                   # LoadBalancer Service routing traffic to ready pods
    │   ├── deployment-v1.yaml             # HA Deployment (3 replicas, PDB, anti-affinity, preStop, limits)
    │   ├── pdb.yaml                       # PodDisruptionBudget (policy/v1, minAvailable: 2)
    │   └── hpa.yaml                       # HorizontalPodAutoscaler (autoscaling/v2, CPU 70%, 3..10)
    └── 04-rollout-v2/
        ├── configmap-app-v2.yaml          # Updated ConfigMap bumping APP_VERSION to v2.0.0
        └── deployment-v2.yaml             # v2 Deployment rollout (maxUnavailable: 0, maxSurge: 1)
```

---

## What This Project Covers

### 1. Cluster Provisioning & Autoscaling (`gcloud`)
- **Automated Cluster Creation (`scripts/01-create-cluster.sh`):** Provisions a GKE Standard cluster parameterized via `PROJECT_ID`, `ZONE`, `CLUSTER_NAME`, `MACHINE_TYPE`, `MIN_NODES`, and `MAX_NODES`, enabling autoscaling, auto-repair, and auto-upgrade.
- **Custom Workload Node Pool (`scripts/02-add-nodepool.sh`):** Adds a dedicated node pool (`workload=app,tier=production`) with independent autoscaling bounds and optional scheduling taints.
- **Production Add-Ons & Telemetry:** Enables `HttpLoadBalancing`, `HorizontalPodAutoscaling`, and `--logging=SYSTEM,WORKLOAD` / `--monitoring=SYSTEM,WORKLOAD`.
- **Cost-Safe Teardown (`scripts/99-teardown.sh`):** Deletes the cluster with `--quiet` and checks for leftover forwarding rules or persistent disks.

### 2. Production-Hardened Deployments & Probe Debugging (`kubectl` & YAML)
- **Environment Configuration (`manifests/01-config/`):** Demonstrates single-variable `env`, bulk `envFrom` (`configMapRef`), and selective `valueFrom.configMapKeyRef` injection rendered cleanly by `nginxinc/nginx-unprivileged:1.27-alpine`.
- **Resource Governance & Security Context:** Enforces CPU/memory `requests` and `limits`, `runAsNonRoot: true`, `allowPrivilegeEscalation: false`, and dropped Linux capabilities.
- **Readiness Probe Debugging Lab (`manifests/02-lab-broken-probe/` + [`docs/readiness-probe-runbook.md`](./docs/readiness-probe-runbook.md)):** Reproduces a real `Running` (`0/1 READY`) outage with empty Service Endpoints caused by a broken `readinessProbe` path, alongside step-by-step `kubectl describe` triage and remediation.
- **High-Availability Architecture (`manifests/03-ha-prod/`):** Combines 3 replicas, `RollingUpdate` (`maxUnavailable: 0`, `maxSurge: 1`), `preStop` graceful connection draining, `podAntiAffinity` across `kubernetes.io/hostname`, tuned `readinessProbe` + `livenessProbe`, and a `PodDisruptionBudget` (`minAvailable: 2`).

### 3. Production Operations, Scaling & Zero-Downtime Rollouts
- **Observability & Scaling (`scripts/03-inspect-and-scale.sh`):** Inspects deployments, ReplicaSets, pods, PDBs, and aggregated logs (`kubectl logs -l ...`), runs imperative scaling, and applies CPU-based `HorizontalPodAutoscaler` (`autoscaling/v2`).
- **Zero-Downtime Updates & Rollbacks (`scripts/04-zero-downtime-rollout.sh`):** Polls the Service HTTP endpoint continuously while rolling out `v1` → `v2`, asserts zero non-200 responses, inspects `kubectl rollout history`, and optionally executes `kubectl rollout undo`.

---

## Tech Stack

| Component | Tools & Standards |
| :--- | :--- |
| **Cloud Platform** | Google Cloud Platform (GCP) — Google Kubernetes Engine (GKE) |
| **CLIs & Automation** | `gcloud`, `kubectl`, POSIX Bash (`set -euo pipefail`) |
| **Kubernetes APIs** | `apps/v1` (Deployment), `v1` (Namespace, ConfigMap, Service, Pod), `policy/v1` (PodDisruptionBudget), `autoscaling/v2` (HPA) |
| **Container Runtime** | `nginxinc/nginx-unprivileged:1.27-alpine` (non-root on port `8080`) |
| **Local Validation** | `bash -n`, `kubectl apply --dry-run=client` (or offline PyYAML / `kubeconform`), `kind` |

---

## Quick Start

### Prerequisites
- [Google Cloud SDK (`gcloud`)](https://cloud.google.com/sdk/docs/install) authenticated (`gcloud auth login`) with an active billing-enabled GCP project (only required for live GKE provisioning).
- [`kubectl`](https://kubernetes.io/docs/tasks/tools/) and `bash` installed locally.
- *(Optional)* `kind` or Docker Desktop Kubernetes if running the manifests locally without GKE.

### 1. Local Offline Testing & Validation (Zero Cloud Cost)
Before provisioning real GCP resources, you can spin up a 4-node local Kubernetes cluster with [`kind-cluster.yaml`](./kind-cluster.yaml) (`1` control-plane + `3` workers) to verify `podAntiAffinity`, `PodDisruptionBudget`, probe debugging, and rolling updates completely offline:

```bash
# Create the 4-node kind cluster, wait for Ready nodes, and validate all manifests
./scripts/00-local-kind.sh up

# Or run standalone syntax & manifest checks at any time
./scripts/validate-local.sh

# Tear down the local cluster when finished
./scripts/00-local-kind.sh down
```

### 2. Provision GKE Cluster & Autoscaling Node Pool
```bash
export PROJECT_ID="your-gcp-project-id"
export ZONE="us-central1-a"
export CLUSTER_NAME="gke-prod-lab"

./scripts/01-create-cluster.sh
./scripts/02-add-nodepool.sh
```

### 3. Run the Readiness Probe Debugging Lab
Follow [`docs/readiness-probe-runbook.md`](./docs/readiness-probe-runbook.md) to deploy the misconfigured manifest (`0/1 READY`, empty Service Endpoints), diagnose via `kubectl describe pod`, and apply the fix.

### 4. Deploy the HA Production Stack (`v1`)
```bash
kubectl apply -f manifests/01-config/namespace.yaml
kubectl apply -f manifests/01-config/configmap-app.yaml
kubectl apply -f manifests/01-config/nginx-conf-configmap.yaml
kubectl apply -f manifests/03-ha-prod/
```

### 5. Inspect, Scale & Execute Zero-Downtime Rollout (`v1` → `v2`)
```bash
./scripts/03-inspect-and-scale.sh
PERFORM_ROLLBACK=true ./scripts/04-zero-downtime-rollout.sh
```

### 6. Tear Down Cloud Resources
```bash
./scripts/99-teardown.sh
```

---

## Roadmap
- [x] Functional specification ([`spec.md`](./spec.md)), architecture diagram ([`docs/architecture.png`](./docs/architecture.png)), and SRE documentation
- [x] GKE cluster & custom autoscaling node-pool provisioning + cost-safe teardown scripts
- [x] Broken readiness probe lab manifests & incident runbook ([`docs/readiness-probe-runbook.md`](./docs/readiness-probe-runbook.md))
- [x] Production HA manifests (`v1`, `v2`, `ConfigMap`, `Service`, `PodDisruptionBudget`, `HPA`)
- [x] Zero-downtime rollout verification script & local offline validation suite (`scripts/validate-local.sh`)
