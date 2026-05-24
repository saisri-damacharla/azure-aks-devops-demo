# Architecture

## Overview

This project demonstrates an enterprise-grade, cloud-native deployment pattern on Azure.
A multi-service application (Python FastAPI backend + nginx frontend) is built through
Azure DevOps CI/CD pipelines, published to Azure Container Registry, and deployed to
Azure Kubernetes Service across isolated namespaces for dev and prod.

---

## Architecture Diagram

```mermaid
flowchart TD
    DEV["Developer\npush / PR"]:::actor

    subgraph ADO["Azure DevOps"]
        CI["CI Pipeline\nTest → Build → Push"]
        CD["CD Pipeline\nDev → Smoke Test → [Approve] → Prod"]
        INFRA["Infra Pipeline\nTerraform Plan → [Approve] → Apply"]
    end

    subgraph ACR["Azure Container Registry"]
        IMG_BE["backend:tag"]
        IMG_FE["frontend:tag"]
    end

    subgraph AKS["Azure Kubernetes Service"]
        subgraph NS_DEV["Namespace: demo-dev"]
            FE_DEV["frontend\nDeployment × 2"]
            BE_DEV["backend\nDeployment × 2"]
            HPA_DEV["HPA\n2–3 replicas"]
        end
        subgraph NS_PROD["Namespace: demo-prod"]
            FE_PROD["frontend\nDeployment × 2"]
            BE_PROD["backend\nDeployment × 2"]
            HPA_PROD["HPA\n2–10 replicas"]
        end
        ING["nginx Ingress\nController"]
    end

    subgraph INFRA_LAYER["Azure Infrastructure (Terraform)"]
        KV["Key Vault\n+ CSI Driver"]
        LAW["Log Analytics\nWorkspace"]
        CI_ADDON["Container\nInsights"]
        PROM["Prometheus +\nGrafana"]
        ALERTS["Azure Monitor\nAlert Rules"]
    end

    DEV -->|"git push"| CI
    CI -->|"docker push"| ACR
    CI -->|"triggers"| CD
    CD -->|"kubectl apply"| NS_DEV
    CD -->|"kubectl apply\n[gated]"| NS_PROD
    DEV -->|"terraform changes"| INFRA

    ING --> FE_DEV
    ING --> FE_PROD
    FE_DEV --> BE_DEV
    FE_PROD --> BE_PROD

    AKS --> CI_ADDON --> LAW
    AKS --> PROM --> LAW
    LAW --> ALERTS
    KV --> AKS

    classDef actor fill:#0078d4,color:#fff,stroke:none
    classDef azure fill:#0f3460,color:#e0e0e0,stroke:#0078d4
```

---

## Component Breakdown

### Applications

| Component | Technology | Image | Port |
|---|---|---|---|
| Backend API | Python 3.12 / FastAPI | `acr/backend:tag` | 8000 |
| Frontend | nginx 1.27 / HTML+JS | `acr/frontend:tag` | 80 |

**Traffic flow**: Internet → Azure Load Balancer → nginx Ingress Controller →
`frontend-service:80` → nginx (in container) proxies `/api/*` → `backend-service:8000`.

### CI/CD Pipelines

Three pipelines defined under `pipelines/`:

| Pipeline | File | Trigger |
|---|---|---|
| CI – Build & Test | `ci-pipeline.yml` | Push to `main` / `feature/*` |
| CD – Deploy to AKS | `cd-pipeline.yml` | CI pipeline completes on `main` |
| Infra – Terraform | `infra-pipeline.yml` | Changes to `terraform/**` |

The CD pipeline uses Azure DevOps **Environments** with a required approval check on
`aks-demo-prod` to gate production deployments. All pipeline stages log their outcomes
to the ADO run history for audit purposes.

### Infrastructure (Terraform)

Modules under `terraform/modules/` are composed by environment roots:

| Module | Resources provisioned |
|---|---|
| `aks` | AKS cluster, system + app node pools, ACR pull RBAC |
| `acr` | Container Registry, diagnostic settings |
| `keyvault` | Key Vault (RBAC mode), secrets, AKS RBAC binding |
| `monitoring` | Log Analytics Workspace, Container Insights, action group, metric alerts |

State is stored in Azure Blob Storage with environment-specific state files.

### Kubernetes Design Decisions

| Decision | Rationale |
|---|---|
| Two node pools (system + app) | Prevents application workloads from evicting system pods |
| `topologySpreadConstraints` | Distributes pods across nodes for HA |
| `RollingUpdate` with `maxUnavailable: 0` | Zero-downtime deployments |
| HPA on CPU + Memory | Handles both compute-bound and memory-bound traffic spikes |
| `readOnlyRootFilesystem: true` | Reduces attack surface; follows AKS pod security standards |
| ClusterIP for backend | Not exposed externally; only reachable via frontend proxy |

### Observability Stack

| Layer | Tool | Purpose |
|---|---|---|
| Container metrics | Azure Monitor Container Insights | Node/pod/container CPU, memory, restarts |
| Application metrics | Prometheus (annotated scraping) | Custom `api_requests_total`, `api_uptime_seconds` |
| Visualisation | Grafana (kube-prometheus-stack) | Pre-built k8s dashboards + custom panels |
| Log queries | KQL in Log Analytics | Post-migration analysis, alert tuning |
| Alerting | Azure Monitor metric alerts | Pod restarts, node CPU > 85%, memory > 90% |

---

## Security Posture

- Cluster uses **SystemAssigned managed identity** – no service principal with rotating secrets
- **ACR pull** granted via RBAC to kubelet identity (not admin credentials)
- **Key Vault** uses RBAC authorisation mode, not legacy vault access policies
- **Network policy** enabled (Azure CNI) – pods deny all traffic by default
- Containers run as **non-root** (`runAsNonRoot: true`, UID 1000)
- **Key Vault Secrets Store CSI Driver** injects secrets at mount time, not baked into images
- Pipeline service connections use **Workload Identity Federation** (no secrets in ADO)
