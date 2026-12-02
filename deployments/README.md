# ARDA Platform Deployments

Shared Helm-first deployment architecture supporting **local `k3d`** and **multi-cloud K3s** (AWS + Oracle Cloud + GCP) with external managed PostgreSQL (**Neon** for ARDA Core and Reliability `pgvector`, and **AWS RDS `db.t4g.micro` Free Tier** for Temporal persistence in cloud).

## Architecture Overview

| Workload | Local (`k3d`, `values-local.yaml`) | Multi-Cloud K3s (`values-k3s.yaml`) |
|---|---|---|
| ARDA Core PostgreSQL (`arda`) | External Neon (`DATABASE_URL` pooled, `DATABASE_DIRECT_URL` direct) | Separate production Neon project/branch (`sslmode=require`) |
| ARDA Reliability PostgreSQL (`arda_reliability` + `pgvector`) | External Neon (`RELIABILITY_DATABASE_URL` pooled, `RELIABILITY_DATABASE_DIRECT_URL` direct) | Separate production Neon project/branch (`sslmode=require`) |
| Temporal Persistence (`temporal`, `temporal_visibility`) | Dedicated Neon dev/test project (direct endpoint) | Dedicated AWS RDS `db.t4g.micro` Free Tier in private VPC subnets (`rds.force_ssl=1`, `global-bundle.pem`) |
| ARDA Core Services (`gateway`, `registry`, `execution`, `worker`, `reliability-service`, `redpanda`, `vault`, `temporal`) | Local Docker `k3d` node | AWS K3s worker (`10.20.0.2`, `workload=core`) |
| `review` Service | Local Docker `k3d` node | Oracle Cloud worker 1 (`10.20.0.3`, `workload=light:NoSchedule`) |
| Async / Experimental Workers | Local Docker `k3d` node | Oracle worker 2 (`10.20.0.4`, `workload=async:NoSchedule`), GCP worker (`10.20.0.5`, `workload=experimental:NoSchedule`) |
| Mesh & Pod Overlay Networking | Docker bridge | WireGuard full mesh (`wg0`, `10.20.0.0/24`) + Flannel VXLAN over `wg0` |

## Directory Structure

- [`helm/arda-platform/`](./helm/arda-platform/) — Shared Helm chart (`values-local.yaml` for `k3d`, `values-k3s.yaml` for multi-cloud K3s).
- [`k3d/`](./k3d/) — Local `k3d` cluster configuration and walk-through.
- [`terraform/`](./terraform/) — Multi-cloud compute, VPC/VCN/SG networking, AWS RDS Free Tier Temporal DB, and generated Ansible inventory.
- [`ansible/`](./ansible/) — Automated WireGuard full-mesh, K3s cluster over `wg0`, `cert-manager`, AWS RDS CA `ConfigMap`, and Argo CD bootstrap.
- [`argocd/`](./argocd/) — Let's Encrypt `ClusterIssuer` and Argo CD `Application` tracking `values-k3s.yaml`.
- [`VERSIONS.md`](./VERSIONS.md) — Pinned versions across Terraform, K3s, Helm charts, container runtimes, and GitHub Actions.
- `archive/` *(gitignored)* — Archived legacy in-cluster PostgreSQL manifests retained only for reference.

## Quick Start Paths

### Option A — Local Development (`k3d` + Neon)

See [`deployments/k3d/README.md`](./k3d/README.md) for the step-by-step setup (`k3d cluster create`, local Docker builds, `arda-platform-secrets`, and `helm upgrade --install`).

### Option B — Multi-Cloud K3s (Terraform -> Ansible -> Argo CD)

1. **Publish Container Images (GHCR)**:
   Ensure [`.github/workflows/build-push.yml`](../.github/workflows/build-push.yml) has pushed immutable images matching `image.tag` in [`values-k3s.yaml`](./helm/arda-platform/values-k3s.yaml) (no `latest` tags).
2. **Provision Compute, Networking & Temporal RDS**:
   Follow [`deployments/terraform/README.md`](./terraform/README.md) (`terraform init && terraform apply`). Note `temporal_rds_endpoint` output and verify the generated `deployments/ansible/inventory/hosts.ini`.
3. **Configure WireGuard, K3s, `cert-manager`, RDS CA & Argo CD**:
   Follow [`deployments/ansible/README.md`](./ansible/README.md) (`ansible-playbook playbooks/site.yml`).
4. **Supply Secrets & Enable GitOps Sync**:
   Create the `arda-platform-secrets` Secret in namespace `arda` (and create the `temporal_visibility` DB on RDS if needed), customize the domain/ACME email in `values-k3s.yaml` and `cluster-issuer.yaml`, then apply [`deployments/argocd/`](./argocd/README.md).

## Operational Notes

- **Neon Compute Suspension**: Neon scales idle free/dev compute to zero after inactivity. The Go services retry initial DB connections with exponential backoff, and Temporal/Go health checks reflect transient outages via `/healthz` and Prometheus DB pool metrics (`arda_db_pool_*` / `arda_reliability_db_pool_*`) instead of crashing immediately on transient DNS/EOF flaps.
- **Database Migrations**: Migrations never run concurrently from every application pod replica; they execute as dedicated pre-install/pre-upgrade Helm hook Jobs using **direct** Neon URLs (`DATABASE_DIRECT_URL` and `RELIABILITY_DATABASE_DIRECT_URL`), while application pods use `-pooler` endpoints.
- **Security**: Never commit `*.tfvars`, `hosts.ini`, `.kube/`, `*.pem`, `.env`, or `Secret` manifests containing live Neon/RDS credentials.
