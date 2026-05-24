# Operational Runbook

## Table of Contents
1. [Prerequisites](#prerequisites)
2. [First-Time Setup](#first-time-setup)
3. [Day-to-Day Operations](#day-to-day-operations)
4. [Scaling Procedures](#scaling-procedures)
5. [Rollback Procedures](#rollback-procedures)
6. [Monitoring & Alerting](#monitoring--alerting)

---

## Prerequisites

| Tool | Min version | Install |
|---|---|---|
| Azure CLI | 2.60+ | `brew install azure-cli` |
| kubectl | 1.29+ | `az aks install-cli` |
| Terraform | 1.7+ | `brew install terraform` |
| Helm | 3.14+ | `brew install helm` |
| Docker | 25+ | docker.com |

```bash
# Authenticate to Azure
az login
az account set --subscription "YOUR_SUBSCRIPTION_ID"

# Get AKS credentials (merge into ~/.kube/config)
az aks get-credentials \
  --resource-group rg-aks-demo-dev \
  --name aks-demo-dev \
  --overwrite-existing
```

---

## First-Time Setup

### 1. Bootstrap Terraform remote state storage

```bash
# Run once per environment before any terraform commands
LOCATION="australiaeast"
RG="rg-tfstate"
SA="satfstatedev001"   # change for prod: satfstateprod001

az group create --name $RG --location $LOCATION
az storage account create --name $SA --resource-group $RG --sku Standard_LRS --allow-blob-public-access false
az storage container create --name tfstate --account-name $SA
```

### 2. Provision infrastructure (dev)

```bash
cd terraform/environments/dev
terraform init
terraform plan -var-file=terraform.tfvars -out=tfplan
terraform apply tfplan
```

### 3. Install nginx ingress controller

```bash
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm repo update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx --create-namespace \
  --set controller.replicaCount=2 \
  --set controller.service.annotations."service\.beta\.kubernetes\.io/azure-load-balancer-health-probe-request-path"=/healthz
```

### 4. Install Prometheus stack

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --values kubernetes/monitoring/prometheus-values.yaml
```

### 5. Apply Kubernetes base manifests

```bash
export NAMESPACE=demo-dev
export IMAGE_TAG=latest
export ACR_LOGIN_SERVER=$(terraform -chdir=terraform/environments/dev output -raw acr_login_server)

# Apply with token substitution (envsubst)
envsubst < kubernetes/namespaces/namespaces.yaml | kubectl apply -f -
envsubst < kubernetes/backend/configmap.yaml    | kubectl apply -f -
envsubst < kubernetes/backend/deployment.yaml   | kubectl apply -f -
envsubst < kubernetes/backend/service.yaml      | kubectl apply -f -
envsubst < kubernetes/backend/hpa.yaml          | kubectl apply -f -
envsubst < kubernetes/frontend/deployment.yaml  | kubectl apply -f -
envsubst < kubernetes/frontend/service.yaml     | kubectl apply -f -
envsubst < kubernetes/frontend/ingress.yaml     | kubectl apply -f -
```

---

## Day-to-Day Operations

### Check cluster health

```bash
kubectl get nodes -o wide
kubectl get pods -n demo-dev
kubectl get pods -n demo-prod
kubectl top nodes
kubectl top pods -n demo-prod
```

### View application logs

```bash
# Backend logs (last 100 lines, follow)
kubectl logs -n demo-prod -l app=backend --tail=100 -f

# Frontend logs
kubectl logs -n demo-prod -l app=frontend --tail=50

# Previous container logs (after a crash)
kubectl logs -n demo-prod -l app=backend --previous
```

### Describe a pod (for event/probe failures)

```bash
kubectl describe pod -n demo-prod -l app=backend
```

### Exec into a running container

```bash
kubectl exec -it -n demo-prod \
  $(kubectl get pod -n demo-prod -l app=backend -o jsonpath='{.items[0].metadata.name}') \
  -- /bin/sh
```

---

## Scaling Procedures

### Manual scale (emergency)

```bash
# Scale backend to 5 replicas immediately
kubectl scale deployment backend -n demo-prod --replicas=5

# Verify
kubectl rollout status deployment/backend -n demo-prod
```

### Update HPA bounds

Edit `kubernetes/backend/hpa.yaml` and update `minReplicas` / `maxReplicas`, then:

```bash
envsubst < kubernetes/backend/hpa.yaml | kubectl apply -f -
kubectl get hpa -n demo-prod
```

### Node pool scale (infrastructure)

Update `app_node_max_count` in `terraform/environments/prod/terraform.tfvars` then run
the infra pipeline (or `terraform apply` locally after plan review).

---

## Rollback Procedures

### Application rollback (via kubectl)

```bash
# View rollout history
kubectl rollout history deployment/backend -n demo-prod

# Roll back to previous version
kubectl rollout undo deployment/backend -n demo-prod

# Roll back to specific revision
kubectl rollout undo deployment/backend -n demo-prod --to-revision=3

# Verify
kubectl rollout status deployment/backend -n demo-prod
kubectl get pods -n demo-prod -l app=backend
```

### Application rollback (via Azure DevOps)

1. Navigate to the CD pipeline run history.
2. Find the last known-good run.
3. Click **Re-run** → this re-deploys the previously tagged image.

### Infrastructure rollback (Terraform)

Terraform does not have a built-in rollback. Options:

1. Revert the Terraform code change in Git, raise a PR, merge, and let the infra
   pipeline re-apply the previous configuration.
2. For emergencies, run `terraform apply` locally from the previous commit's working
   directory using the existing remote state.

---

## Monitoring & Alerting

### Alert response matrix

| Alert | Severity | First action |
|---|---|---|
| Pod restart loop (> 5 restarts/5 min) | Warning | `kubectl describe pod`, check logs for OOM or bad config |
| Node CPU > 85% for 10 min | Warning | Check HPA, consider manual scale or node pool resize |
| Node memory > 90% for 10 min | Critical | Identify memory-leaking pods with `kubectl top`, evict or restart |

### Silencing a noisy alert temporarily

```bash
# Via Azure CLI
az monitor metrics alert update \
  --name "aks-node-cpu-high" \
  --resource-group rg-aks-demo-prod \
  --enabled false

# Re-enable after investigation
az monitor metrics alert update \
  --name "aks-node-cpu-high" \
  --resource-group rg-aks-demo-prod \
  --enabled true
```

### Accessing Grafana

```bash
# Port-forward Grafana to localhost
kubectl port-forward -n monitoring svc/prometheus-grafana 3000:80
# Open: http://localhost:3000  (admin / value from Key Vault)
```
