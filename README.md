# azure-aks-devops-demo

End-to-end reference implementation of an enterprise Azure DevOps CI/CD workflow
delivering a containerised multi-service application to Azure Kubernetes Service.

Covers: multi-stage pipelines with gated approvals · Docker image versioning to ACR ·
Kubernetes manifests with HPA and zero-downtime rolling updates · Terraform IaC modules
for AKS, ACR, Key Vault, and Log Analytics · Prometheus + Azure Monitor Container
Insights observability · KQL alert tuning.

---

## Repository Structure

```
azure-aks-devops-demo/
│
├── apps/
│   ├── backend/              # Python FastAPI REST API
│   │   ├── main.py           #   App code + /health /ready /metrics /api/items
│   │   ├── test_main.py      #   pytest integration tests
│   │   ├── requirements.txt
│   │   └── Dockerfile        #   Multi-stage build, non-root runtime
│   └── frontend/             # nginx static dashboard
│       ├── index.html        #   HTML+JS item management UI
│       ├── nginx.conf        #   Reverse-proxy /api/ to backend-service
│       └── Dockerfile
│
├── pipelines/
│   ├── ci-pipeline.yml       # Test → Build → Push to ACR
│   ├── cd-pipeline.yml       # Deploy Dev → Smoke test → [Approve] → Deploy Prod
│   └── infra-pipeline.yml    # Terraform plan → [Approve] → apply
│
├── terraform/
│   ├── modules/
│   │   ├── aks/              # Cluster, node pools, Container Insights, ACR RBAC
│   │   ├── acr/              # Registry, retention, diagnostic settings
│   │   ├── keyvault/         # Vault (RBAC mode), secrets, AKS binding
│   │   └── monitoring/       # Log Analytics, action group, metric alerts
│   └── environments/
│       ├── dev/              # dev root: main.tf, variables.tf, terraform.tfvars
│       └── prod/             # prod root: same structure, larger node pools
│
├── kubernetes/
│   ├── namespaces/           # demo-dev, demo-prod namespaces + ResourceQuota
│   ├── backend/              # Deployment, Service, HPA, ConfigMap
│   ├── frontend/             # Deployment, Service, Ingress
│   └── monitoring/           # kube-prometheus-stack Helm values
│
├── monitoring/
│   └── alert-rules/
│       └── kql-queries.md    # 8 production-ready KQL queries
│
└── docs/
    ├── architecture.md       # Mermaid diagram + component breakdown
    ├── runbook.md            # Setup, day-2 ops, scaling, rollback procedures
    └── troubleshooting.md    # Pipeline, AKS, alerting failure patterns + fixes
```

---

## Technology Stack

| Layer | Technology |
|---|---|
| Application – backend | Python 3.12, FastAPI, uvicorn |
| Application – frontend | nginx 1.27, HTML5, Vanilla JS |
| Containerisation | Docker (multi-stage builds) |
| Container registry | Azure Container Registry (ACR) |
| Orchestration | Azure Kubernetes Service (AKS) 1.29 |
| CI/CD | Azure DevOps Pipelines (YAML, multi-stage) |
| Infrastructure as Code | Terraform 1.7+ (azurerm ~3.100) |
| Secrets management | Azure Key Vault + Secrets Store CSI Driver |
| Metrics collection | Prometheus (kube-prometheus-stack) + Container Insights |
| Visualisation | Grafana |
| Log analytics | Azure Monitor Log Analytics (KQL) |
| Identity | Azure AD managed identity, RBAC |

---

## Prerequisites

- Azure subscription with Owner or Contributor rights
- Azure DevOps organisation (free tier is sufficient)
- Azure CLI ≥ 2.60, kubectl ≥ 1.29, Terraform ≥ 1.7, Helm ≥ 3.14, Docker ≥ 25

---

## Quick Start

### 1. Clone and configure

```bash
git clone https://github.com/YOUR_ORG/azure-aks-devops-demo.git
cd azure-aks-devops-demo
```

Edit `terraform/environments/dev/terraform.tfvars` – replace every placeholder with
your own values (resource names, subscription IDs, email addresses).

### 2. Bootstrap Terraform state storage

```bash
az group create --name rg-tfstate --location australiaeast
az storage account create --name satfstatedev001 --resource-group rg-tfstate --sku Standard_LRS
az storage container create --name tfstate --account-name satfstatedev001
```

### 3. Provision infrastructure

```bash
cd terraform/environments/dev
terraform init
terraform plan -var-file=terraform.tfvars -out=tfplan
terraform apply tfplan
```

### 4. Set up Azure DevOps pipelines

1. In Azure DevOps, create a new project.
2. Create **Environments**: `aks-demo-dev` and `aks-demo-prod`.
3. Add a **required approval** check to `aks-demo-prod`.
4. Create **Variable Groups**: `aks-demo-ci`, `aks-demo-dev-vars`, `aks-demo-prod-vars`,
   `aks-demo-infra` (see variable reference below).
5. Create three pipelines pointing to `pipelines/ci-pipeline.yml`,
   `pipelines/cd-pipeline.yml`, and `pipelines/infra-pipeline.yml`.

### 5. Install cluster add-ons

```bash
az aks get-credentials --resource-group rg-aks-demo-dev --name aks-demo-dev

# nginx ingress
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx --create-namespace

# Prometheus + Grafana
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  --values kubernetes/monitoring/prometheus-values.yaml
```

### 6. Run the CI pipeline

Push a commit to `main`. The CI pipeline will test the backend, build both Docker images,
push them to ACR, and trigger the CD pipeline. After smoke tests pass on dev, approve
the deployment gate in Azure DevOps to promote to production.

---

## Variable Groups Reference

### `aks-demo-ci`

| Variable | Example |
|---|---|
| `ACR_LOGIN_SERVER` | `acrdemodev001.azurecr.io` |
| `ACR_SERVICE_CONNECTION` | `sc-acr-demo` |

### `aks-demo-dev-vars` / `aks-demo-prod-vars`

| Variable | Example |
|---|---|
| `AKS_SERVICE_CONNECTION` | `sc-aks-dev` |
| `AKS_RESOURCE_GROUP` | `rg-aks-demo-dev` |
| `AKS_CLUSTER_NAME` | `aks-demo-dev` |
| `DEV_INGRESS_HOST` | `demo-dev.yourdomain.com` |

### `aks-demo-infra`

| Variable | Note |
|---|---|
| `ARM_CLIENT_ID` | Mark as secret |
| `ARM_CLIENT_SECRET` | Mark as secret |
| `ARM_SUBSCRIPTION_ID` | Mark as secret |
| `ARM_TENANT_ID` | Mark as secret |
| `AZURE_SERVICE_CONNECTION` | ADO service connection name |

---

## Design Decisions

**Why two node pools?**  
The `system` pool is tainted `CriticalAddonsOnly=true:NoSchedule`, preventing application
workloads from being scheduled there. This protects CoreDNS and metrics-server from
resource pressure caused by user workloads.

**Why ClusterIP for the backend?**  
The backend is not externally accessible. All external traffic enters through the nginx
Ingress, hits the frontend, and the frontend's nginx proxy routes `/api/*` to
`backend-service:8000` over the cluster network. This reduces the attack surface and
eliminates the need for backend authentication at the network level.

**Why RBAC mode for Key Vault?**  
Legacy vault access policies are resource-level; RBAC assignments can be scoped to
individual secrets, enabling principle of least privilege per workload identity.

**Why `maxUnavailable: 0` in the rolling update strategy?**  
During migration stabilisation, availability takes precedence over rollout speed.
Setting `maxUnavailable: 0` ensures at least the existing replica count is always
serving traffic during a deployment, at the cost of requiring slightly more headroom.

---

## Further Reading

- [Architecture overview](docs/architecture.md)
- [Operational runbook](docs/runbook.md)
- [Troubleshooting guide](docs/troubleshooting.md)
- [KQL queries for Azure Monitor](monitoring/alert-rules/kql-queries.md)
