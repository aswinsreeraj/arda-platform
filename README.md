# Arda Platform

> **Autonomous Agent Reliability, Determinism & Assurance Platform**

`arda-platform` is the umbrella workspace repository for the Arda platform ecosystem. It unifies the core Go orchestration backend, the Python reliability calibration engine, the React operations console, and the multi-cloud Kubernetes/GitOps deployment stack under a single versioned workspace.

---

## Current Project Status

| Area | Status | Summary |
|---|---|---|
| **Core Backend & Runtime** | Active (`main`) | Multi-tenant Go microservices (`gateway`, `registry`, `execution`, `review`, `worker`, `mcp-server`, `admin`) with HashiCorp Vault BYOK, Temporal durable workflows, dynamic DB/Vault MCP resolution, and fail-closed Tool Gateway guardrails. |
| **Reliability Engine** | Active (`main`) | Python gRPC gate (`pgvector` HNSW + `BAAI/bge-small-en-v1.5`), decomposed Agreement/Density/Coverage scoring, Redpanda HMAC-SHA256 active learning consumer, `/healthz`/`/readyz`/`/metrics` ops endpoints, and 100k-scale ANN benchmarks. |
| **Operations Console** | Active (`main`) | React 19 + TypeScript + Vite 8 console with RBAC workspaces, live `/ws/reviews` WebSocket updates, embedded Super Admin Grafana dashboards, W3C trace propagation, Vitest test suite, and Vercel SPA + `/temporal-api` proxy config. |
| **Observability** | Active | End-to-end OpenTelemetry tracing (Tempo), Prometheus metrics, structured JSON logs (Grafana Alloy -> Loki), and 3 provisioned Grafana dashboards. |
| **Containerization & Local K8s** | Verified (`k3d` + Neon) | Non-root `linux/amd64` Dockerfiles for Go and Python services; shared Helm chart ([`deployments/helm/arda-platform`](./deployments/helm/arda-platform)) validated on `k3d` with external Neon PostgreSQL and lifecycle migration/bootstrap Jobs. |
| **Multi-Cloud K3s & GitOps** | Provisioned | Terraform (AWS EC2 + RDS Free Tier for Temporal, OCI, GCP), Ansible (WireGuard mesh `wg0`, K3s `v1.37.2+k3s1`, `cert-manager`, RDS CA, Argo CD), Argo CD auto-sync (`values-k3s.yaml`, Let's Encrypt TLS), and GitHub Actions CI + GHCR build/push workflows. |

---

## 🏗️ Architecture & Repositories

The platform consists of three core repositories linked as Git submodules, alongside the root infrastructure & deployment manifests:

| Component | Repository | Stack | Responsibility |
| :--- | :--- | :--- | :--- |
| **Backend & Runtime** | [`arda`](./arda) | Go (`1.27+`), Temporal, PostgreSQL, HashiCorp Vault | Agent lifecycle, LLM execution loop, dynamic MCP tool sandboxing, audit trails, and human-in-the-loop review orchestration. |
| **Reliability Service** | [`arda-reliability-service`](./arda-reliability-service) | Python (`3.15+`), gRPC, PostgreSQL + `pgvector`, Redpanda | Semantic evidence validation, calibration scoring (Agreement, Density, Coverage), vector embeddings, and feedback ingestion. |
| **Operations Console** | [`arda-frontend`](./arda-frontend) | React 19, Vite 8, TypeScript, TailwindCSS, Vitest | Multi-tenant UI for agents, review queues, audit logs, platform configuration, Grafana embedding, and live WebSocket streaming. |
| **Deployments & GitOps** | [`deployments`](./deployments) | Helm, Terraform, Ansible, Argo CD, `k3d`, GitHub Actions | Local `k3d` + Neon validation, multi-cloud K3s provisioning (AWS + OCI + GCP over WireGuard), and declarative Argo CD delivery. |

---

## 🚀 Getting Started

### 1. Prerequisites
- **Git** (`>= 2.30`)
- **Docker & Docker Compose** (`v2+`)
- **Go** (`1.27.1+`)
- **Node.js** (`v20+`) & `npm`
- **Python** (`3.15+`) & `uv`

### 2. Cloning the Platform
Clone with submodules initialized:

```bash
git clone --recurse-submodules git@github.com:aswinsreeraj/arda-platform.git
cd arda-platform
```

If already cloned without submodules:
```bash
git submodule update --init --recursive
```

---

## 🛠️ Local Development Scripts

The workspace provides root-level orchestration scripts for full-stack local development:

### Starting the Entire Stack
Starts the local Docker infrastructure containers (Postgres, `pgvector` Postgres, Vault, Temporal, Temporal UI, Redpanda, Prometheus, Loki, Tempo, Grafana, Alloy) and local application processes (`mcp-server`, `registry`, `reliability`, `worker`, `gateway`, `frontend`):
```bash
./run-arda.sh start
```

### Checking Stack Status & Ports
```bash
./run-arda.sh status
```

| Service | Port | Endpoint / Health Check |
| :--- | :--- | :--- |
| **Frontend UI** | `5174` | `http://localhost:5174` |
| **API Gateway** | `8000` | `http://localhost:8000/healthz` |
| **Agent Registry** | `50051` / `8089` | gRPC `:50051` / HTTP `:8089/healthz` |
| **Reliability Service** | `50053` / `8081` | gRPC `:50053` / ops HTTP `:8081/healthz` |
| **Mock MCP Server** | `8085` | `http://localhost:8085` |
| **Temporal Server & UI** | `7233` / `8233` | gRPC `:7233` / UI `http://localhost:8233` |
| **Primary Postgres** | `5432` | `localhost:5432` (`arda`) |
| **Reliability Postgres** | `5433` | `localhost:5433` (`arda_reliability`) |
| **Redpanda Kafka** | `19092` (`9092` internal) | `localhost:19092` |
| **HashiCorp Vault** | `8200` | `http://localhost:8200` |
| **Grafana / Prometheus** | `3001` / `9090` | `http://localhost:3001` / `http://localhost:9090` |
| **Tempo / Loki / Alloy** | `3200` / `3100` / `12345` | Trace OTLP `:4317`/`:4318`, logs `:3100` |

### Stopping & Resetting the Stack
```bash
# Stop all processes and Docker infrastructure
./run-arda.sh stop

# Reset tenant, agent, version, tool, review, and vector data while preserving superadmin & migrations
./reset-arda.sh -y
```

---

## ☁️ Kubernetes, Multi-Cloud & CI/CD

See [`deployments/README.md`](./deployments/README.md) and [`deployments/VERSIONS.md`](./deployments/VERSIONS.md) for deployment workflows and pinned versions:

- **Local Kubernetes (`k3d` + Neon)**: [`deployments/k3d/README.md`](./deployments/k3d/README.md)
- **Multi-Cloud Provisioning (Terraform — AWS + OCI + GCP)**: [`deployments/terraform/README.md`](./deployments/terraform/README.md)
- **Cluster Mesh & Bootstrap (Ansible — WireGuard + K3s + cert-manager + Argo CD)**: [`deployments/ansible/README.md`](./deployments/ansible/README.md)
- **GitOps Delivery (Argo CD)**: [`deployments/argocd/README.md`](./deployments/argocd/README.md)
- **CI & Container Images**: [`.github/workflows/ci.yml`](./.github/workflows/ci.yml) (Helm lint/template, Terraform validate, Go vet/unit tests, Reliability Ruff/Mypy/Pytest) and [`.github/workflows/build-push.yml`](./.github/workflows/build-push.yml) (multi-target GHCR images for `gateway`, `registry`, `execution`, `review`, `worker`, `admin`, `migrate`, and `reliability-service`).

---

## 🔄 Submodule Workflow Guide

### Pulling Latest Updates for All Repositories
```bash
git submodule update --remote --merge
```

### Committing Inside a Submodule
Each directory (`arda`, `arda-frontend`, `arda-reliability-service`) is an independent Git repository:

```bash
cd arda
git checkout main
# ... make changes ...
git add .
git commit -m "feat: new capability"
git push origin main
```

### Updating Parent Commit Pointer
After pushing commits in submodules, update the parent reference:

```bash
cd /path/to/arda-platform
git add arda
git commit -m "chore: bump arda to latest commit"
git push origin main
```
