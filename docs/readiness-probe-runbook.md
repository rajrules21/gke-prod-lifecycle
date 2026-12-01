# Incident Runbook: Pods Running (`0/1 READY`) with Empty Service Endpoints

## Symptom
- Users report `503` / connection timeouts on `probe-lab-svc`.
- `kubectl get pods -n prod-app -l app=probe-lab` shows pods in `Running` phase, but `READY` remains `0/1`.
- `kubectl get endpoints probe-lab-svc -n prod-app` shows `<none>`.

## 1. Reproduce the Incident
```bash
kubectl apply -f manifests/01-config/namespace.yaml
kubectl apply -f manifests/01-config/configmap-app.yaml
kubectl apply -f manifests/01-config/nginx-conf-configmap.yaml
kubectl apply -f manifests/02-lab-broken-probe/service.yaml
kubectl apply -f manifests/02-lab-broken-probe/deployment-broken.yaml
```

## 2. Diagnostic Workflow
```bash
# 1. Confirm pods are Running but not Ready
kubectl get pods -n prod-app -l app=probe-lab -o wide

# 2. Confirm Service has zero ready Endpoints
kubectl get endpoints probe-lab-svc -n prod-app

# 3. Inspect Pod Events to isolate the failing probe
kubectl describe pod -n prod-app -l app=probe-lab | grep -A 10 "Events:"
```

Expected finding in `Events`:
```text
Warning  Unhealthy  Readiness probe failed: HTTP probe failed with statuscode: 404
```

## 3. Root Cause
The Nginx configuration in `nginx-app-template` serves health checks at `/healthz` (`200 ok`), whereas `deployment-broken.yaml` configures `readinessProbe.httpGet.path: /wrong-healthz`. Because readiness never succeeds, the Endpoints controller excludes all pods from `probe-lab-svc`.

## 4. Remediation & Verification
```bash
# Apply the corrected Deployment pointing readinessProbe to /healthz
kubectl apply -f manifests/02-lab-broken-probe/deployment-fixed.yaml

# Wait for rollout and verify 3/3 pods Ready + 3 active Endpoints
kubectl rollout status deployment/probe-lab -n prod-app --timeout=90s
kubectl get pods -n prod-app -l app=probe-lab
kubectl get endpoints probe-lab-svc -n prod-app
```

## 5. Lab Cleanup
```bash
kubectl delete -f manifests/02-lab-broken-probe/deployment-fixed.yaml
kubectl delete -f manifests/02-lab-broken-probe/service.yaml
```
