# ARDA Pinned Platform & Tooling Versions

Recorded against verified repository configurations, Terraform constraints, Ansible playbooks, Helm charts, and GitHub Actions workflows.

## Infrastructure & Provisioning

| Component | Pinned Version / Constraint | Where Defined |
|---|---|---|
| Terraform CLI | `>= 1.15.0, < 2.0.0` (CI pinned: `1.15.8`) | [versions.tf](./terraform/versions.tf), [ci.yml](../.github/workflows/ci.yml) |
| Terraform `hashicorp/aws` | `~> 6.74` | [versions.tf](./terraform/versions.tf) |
| Terraform `oracle/oci` | `~> 9.15` | [versions.tf](./terraform/versions.tf) |
| Terraform `hashicorp/google` | `~> 8.12` | [versions.tf](./terraform/versions.tf) |
| Terraform `hashicorp/local` | `~> 2.5` | [versions.tf](./terraform/versions.tf) |
| K3s | `v1.37.2+k3s1` | [02-k3s-cluster.yml](./ansible/playbooks/02-k3s-cluster.yml) |
| Helm CLI | `v4.3.0` | [03-platform-bootstrap.yml](./ansible/playbooks/03-platform-bootstrap.yml), [ci.yml](../.github/workflows/ci.yml) |
| `k3d` (local development) | `v5.9.0` | [k3d/README.md](./k3d/README.md) |
| AWS RDS Temporal Engine | PostgreSQL `16.11` (`db.t4g.micro`) | [variables.tf](./terraform/variables.tf) |

## GitOps & Cluster Operators

| Component | Version | Source | Where Defined |
|---|---|---|---|
| `cert-manager` Helm chart | `v1.21.3` | `oci://quay.io/jetstack/charts/cert-manager` | [03-platform-bootstrap.yml](./ansible/playbooks/03-platform-bootstrap.yml) |
| `argo-cd` Helm chart | `10.20.4` | `https://argoproj.github.io/argo-helm` | [03-platform-bootstrap.yml](./ansible/playbooks/03-platform-bootstrap.yml) |
| AWS RDS CA Bundle | `global-bundle.pem` (`ConfigMap/arda-rds-ca`) | `https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem` | [03-platform-bootstrap.yml](./ansible/playbooks/03-platform-bootstrap.yml) |

## Application Build & Runtime Images

| Component | Base Image / Tool Version | Where Defined |
|---|---|---|
| Go Builder | `golang:1.27.4-alpine` (`go.mod`: `go 1.27.1`) | [arda/Dockerfile](../arda/Dockerfile), [arda/go.mod](../arda/go.mod) |
| Go Runtime Base | `alpine:3.21` | [arda/Dockerfile](../arda/Dockerfile) |
| DB Migration Runner (`arda-migrate`) | `migrate/migrate:v4.20.1` | [arda/Dockerfile](../arda/Dockerfile) |
| Python Builder & Runtime | `python:3.15.2-slim` (`requires-python >= 3.15`) | [arda-reliability-service/Dockerfile](../arda-reliability-service/Dockerfile), [pyproject.toml](../arda-reliability-service/pyproject.toml) |
| `uv` Package Manager | `0.13.10` | [arda-reliability-service/Dockerfile](../arda-reliability-service/Dockerfile) |
| Postgres Client Init Container | `postgres:16.11-alpine` | [values.yaml](./helm/arda-platform/values.yaml) |
| Redpanda | `docker.redpanda.com/redpandadata/redpanda:v26.2.7` | [values.yaml](./helm/arda-platform/values.yaml) |
| HashiCorp Vault | `hashicorp/vault:2.0.4` | [values.yaml](./helm/arda-platform/values.yaml) |
| Temporal Server | `temporalio/server:1.32.2` | [values.yaml](./helm/arda-platform/values.yaml) |
| Temporal Admin Tools | `temporalio/admin-tools:1.32.2` | [values.yaml](./helm/arda-platform/values.yaml) |
| Temporal UI | `temporalio/ui:2.58.1` | [values.yaml](./helm/arda-platform/values.yaml) |
| Prometheus (optional) | `prom/prometheus:v3.13.5` | [values.yaml](./helm/arda-platform/values.yaml) |
| Loki (optional) | `grafana/loki:3.7.10` | [values.yaml](./helm/arda-platform/values.yaml) |
| Tempo (optional) | `grafana/tempo:3.1.0` | [values.yaml](./helm/arda-platform/values.yaml) |
| Grafana (optional) | `grafana/grafana:13.3.2` | [values.yaml](./helm/arda-platform/values.yaml) |
| Grafana Alloy (optional) | `grafana/alloy:v1.22.0` | [values.yaml](./helm/arda-platform/values.yaml) |

## GitHub Actions

| Action | Pinned Major | Where Used |
|---|---|---|
| `actions/checkout` | `@v7` | [ci.yml](../.github/workflows/ci.yml), [build-push.yml](../.github/workflows/build-push.yml) |
| `actions/setup-go` | `@v7` | [ci.yml](../.github/workflows/ci.yml) |
| `actions/setup-python` | `@v7` | [ci.yml](../.github/workflows/ci.yml) |
| `astral-sh/setup-uv` | `@v5` | [ci.yml](../.github/workflows/ci.yml) |
| `azure/setup-helm` | `@v5` | [ci.yml](../.github/workflows/ci.yml) |
| `hashicorp/setup-terraform` | `@v4` | [ci.yml](../.github/workflows/ci.yml) |
| `docker/setup-buildx-action` | `@v4` | [build-push.yml](../.github/workflows/build-push.yml) |
| `docker/login-action` | `@v4` | [build-push.yml](../.github/workflows/build-push.yml) |
| `docker/metadata-action` | `@v6` | [build-push.yml](../.github/workflows/build-push.yml) |
| `docker/build-push-action` | `@v7` | [build-push.yml](../.github/workflows/build-push.yml) |
