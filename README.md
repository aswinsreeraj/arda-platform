# Arda Platform

> **Autonomous Agent Reliability, Determinism & Assurance Platform**

`arda-platform` is the umbrella workspace repository for the Arda platform ecosystem. It unifies the core Go orchestration backend, the Python reliability calibration engine, and the React operations console under a single versioned workspace.

---

## 🏗️ Architecture & Repositories

The platform consists of three core repositories linked as Git submodules:

| Component | Repository | Stack | Responsibility |
| :--- | :--- | :--- | :--- |
| **Backend & Runtime** | [`arda`](./arda) | Go, Temporal, PostgreSQL, HashiCorp Vault | Agent lifecycle, LLM execution loop, tool sandboxing, audit trails, and human-in-the-loop review orchestration. |
| **Reliability Service** | [`arda-reliability-service`](./arda-reliability-service) | Python, gRPC, PostgreSQL + pgvector, Redpanda | Semantic evidence validation, calibration scoring (Agreement, Density, Coverage), and vector embeddings. |
| **Operations Console** | [`arda-frontend`](./arda-frontend) | React, Vite, TypeScript, TailwindCSS | Multi-tenant UI for agents, review queues, audit logs, platform configuration, and live WebSocket streaming. |

---

## 🚀 Getting Started

### 1. Prerequisites
- **Git** (>= 2.30)
- **Docker & Docker Compose** (v2+)
- **Go** (1.23+)
- **Node.js** (v18+) & `pnpm` / `npm`
- **Python** (3.11+) & `uv` or `pip`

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

## 🛠️ Orchestration Scripts

The workspace provides root-level orchestration scripts:

### Starting the Entire Stack
Starts all 6 infrastructure containers and 6 platform microservices in dependency order:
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
| **Agent Registry** | `50051` | gRPC `:50051` |
| **Reliability Service**| `50053` | gRPC `:50053` |
| **Mock MCP Server** | `8085` | `http://localhost:8085` |
| **Temporal UI** | `8233` | `http://localhost:8233` |
| **Primary Postgres** | `5432` | `localhost:5432` (`arda`) |
| **Reliability Postgres**| `5433` | `localhost:5433` (`arda_reliability`) |
| **Redpanda Kafka** | `9092` | `localhost:9092` |
| **HashiCorp Vault** | `8200` | `http://localhost:8200` |

### Stopping the Stack
```bash
./run-arda.sh stop
```

### Resetting to Clean Environment
Truncates all tenant, agent, version, tool, review, and vector data while preserving superadmin credentials and schema migrations:
```bash
./reset-arda.sh -y
```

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
