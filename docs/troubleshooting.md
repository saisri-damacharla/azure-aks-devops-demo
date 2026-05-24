# Troubleshooting Guide

A reference for common failure patterns encountered during Azure DevOps pipeline
operations and post-AKS-migration stabilisation.

---

## Pipeline Issues

### Issue: Service connection fails with "Insufficient permissions"

**Symptoms**: Pipeline step fails with `AuthorizationFailed` or `does not have authorization`.

**Root cause**: The service principal or managed identity behind the service connection
lacks the required RBAC role on the target scope.

**Resolution**:
```bash
# Identify the service principal object ID from the service connection in ADO
SP_OID="<objectId from ADO service connection>"

# Grant Contributor on the resource group (adjust scope as needed)
az role assignment create \
  --role "Contributor" \
  --assignee-object-id $SP_OID \
  --scope "/subscriptions/$SUB_ID/resourceGroups/rg-aks-demo-dev"

# For ACR push, grant AcrPush
az role assignment create \
  --role "AcrPush" \
  --assignee-object-id $SP_OID \
  --scope "/subscriptions/$SUB_ID/resourceGroups/rg-aks-demo-dev/providers/Microsoft.ContainerRegistry/registries/acrdemodev001"
```

---

### Issue: Docker push fails with "unauthorized: authentication required"

**Resolution**:
1. Verify the service connection in ADO points to the correct ACR.
2. Check that `admin_enabled = false` in Terraform – the Docker@2 task must use
   the service connection (managed identity), not admin credentials.
3. Confirm the kubelet identity has `AcrPull` and the ADO SP has `AcrPush`.

---

### Issue: `kubectl rollout status` times out in CD pipeline

**Symptoms**: Pipeline stage fails with `error: timed out waiting for the condition`.

**Diagnosis**:
```bash
kubectl get pods -n demo-dev
kubectl describe pod -n demo-dev -l app=backend
kubectl get events -n demo-dev --sort-by='.lastTimestamp'
```

**Common causes and fixes**:

| Root cause | Fix |
|---|---|
| Image pull error (`ErrImagePull`) | Verify ACR → AKS RBAC, check image tag exists in ACR |
| OOMKilled on startup | Increase memory `limits` in deployment.yaml |
| Readiness probe failing | Check `/ready` endpoint response; ensure backend started cleanly |
| Config drift (bad ConfigMap) | Compare live ConfigMap vs. manifest; re-apply |

---

### Issue: Terraform plan shows unexpected destroy/recreate

**Symptoms**: `terraform plan` shows `-/+` (destroy and recreate) for a resource you
didn't intend to change.

**Common causes**:

- `name` or `location` change that forces replacement (immutable field)
- `expiration_date` on Key Vault secrets – mitigated by `lifecycle { ignore_changes }`
  in the module
- AKS version upgrade path – always upgrade node pools, not the control plane alone

**Resolution**: Review the diff carefully. Use `terraform state mv` if the resource
exists under a different address. Never `terraform apply` a destroy of production
infrastructure without a full change review.

---

## AKS / Kubernetes Issues

### Issue: Pods stuck in `Pending` state

```bash
kubectl describe pod <pod-name> -n demo-prod
```

**Common causes**:

| Event message | Cause | Fix |
|---|---|---|
| `Insufficient cpu` / `Insufficient memory` | Node pool at capacity | Scale node pool or reduce resource requests |
| `0/3 nodes are available: 3 node(s) had taint…` | Taint/toleration mismatch | Add toleration or remove taint; check `nodeSelector` |
| `did not match pod anti-affinity rules` | topologySpreadConstraints too strict | Relax `maxSkew` or change `whenUnsatisfiable` |

---

### Issue: CrashLoopBackOff

```bash
# Check the exit code – tells you WHY the container crashed
kubectl describe pod <pod-name> -n demo-prod | grep "Exit Code"

# View logs of the crashed container
kubectl logs <pod-name> -n demo-prod --previous
```

| Exit code | Meaning |
|---|---|
| 1 | Application error (check app logs) |
| 137 | OOMKilled – increase memory limit |
| 143 | SIGTERM – graceful shutdown; check terminationGracePeriodSeconds |

---

### Issue: Frontend returns 502/504 when calling API

**Diagnosis path**:
1. Is the backend pod running? `kubectl get pods -n demo-prod -l app=backend`
2. Does `backend-service` exist? `kubectl get svc -n demo-prod`
3. Can the frontend reach the backend? Exec into frontend pod and `curl http://backend-service:8000/health`
4. Is nginx config correct? Check `proxy_pass` URL in `nginx.conf`

---

### Issue: HPA not scaling

```bash
kubectl describe hpa backend-hpa -n demo-prod
```

**Common causes**:
- `metrics-server` not running: `kubectl get pods -n kube-system | grep metrics`
- Resource `requests` not set on the container (HPA needs requests to calculate utilisation %)
- `minReplicas` already at the target count

---

## Azure Monitor / Alert Issues

### Issue: Alert fires continuously (noisy alert)

**Resolution**:
1. Run the relevant KQL query (see `monitoring/alert-rules/kql-queries.md`) to understand
   the actual metric value vs the threshold.
2. Raise the threshold in the Terraform `monitoring` module and re-apply.
3. Add a `stabilizationWindowSeconds` equivalent by increasing `window_size` from 5 minutes
   to 15 minutes.

**Never delete an alert rule** – disable it (`enabled = false`) while investigating.

---

### Issue: Container Insights shows no data

**Checklist**:
- AKS `oms_agent` block references the correct `log_analytics_workspace_id`
- The Log Analytics workspace and AKS cluster are in the **same subscription**
  (cross-subscription is supported but requires additional RBAC)
- Wait 15 minutes after provisioning – Container Insights has an initial ingestion delay
- Verify the OMS agent daemonset is running: `kubectl get ds -n kube-system omsagent`

---

## Key Vault Issues

### Issue: Pod fails to start with "failed to get key vault token"

**Cause**: The AKS kubelet identity does not have `Key Vault Secrets User` on the vault.

**Resolution**:
```bash
# Verify role assignment
az role assignment list \
  --scope $(az keyvault show --name kv-demo-prod-001 --query id -o tsv) \
  --query "[?roleDefinitionName=='Key Vault Secrets User']" \
  -o table

# If missing, re-run terraform apply – the keyvault module handles this assignment
```

---

## Quick Diagnostics Cheatsheet

```bash
# Cluster-wide pod status
kubectl get pods -A | grep -v Running | grep -v Completed

# Recent events (errors only)
kubectl get events -A --sort-by='.lastTimestamp' | grep -i "warning\|error\|failed"

# Resource usage per namespace
kubectl top pods -n demo-prod --sort-by=memory

# Check ingress
kubectl get ingress -n demo-prod
kubectl describe ingress demo-ingress -n demo-prod

# Check HPA status
kubectl get hpa -A

# ACR repository list (verify image was pushed)
az acr repository list --name acrdemodev001 --output table
az acr repository show-tags --name acrdemodev001 --repository backend --output table
```
