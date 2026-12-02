# Local Kubernetes Deployment with k3d (External Neon PostgreSQL)

This directory contains the local `k3d` cluster configuration for running ARDA on a developer workstation using **Neon (managed PostgreSQL + pgvector)** without deploying in-cluster PostgreSQL StatefulSets.

## Prerequisites
- Docker (`>= 24`)
- `k3d` (`v5.9.0`)
- `kubectl` (`v1.36+`)
- `helm` (`v4.3+`)
- Separate Neon local development databases/branches (`arda`, `arda_reliability`, and `temporal` / `temporal_visibility` for local dev).

## 1. Create the Local Cluster
```bash
k3d cluster create --config deployments/k3d/cluster-config.yaml
```

## 2. Build & Import Local Images (`linux/amd64`)
```bash
# Build Go services & migration image
cd arda
for target in gateway registry execution review worker admin migrate; do
  docker build --platform linux/amd64 --target "$target" -t "arda/$target:dev" .
done

# Build Python Reliability Service
cd ../arda-reliability-service
docker build --platform linux/amd64 -t arda/reliability-service:dev .

# Import into k3d cluster
cd ..
k3d image import -c arda-local \
  arda/gateway:dev arda/registry:dev arda/execution:dev \
  arda/review:dev arda/worker:dev arda/admin:dev arda/migrate:dev \
  arda/reliability-service:dev
```

## 3. Supply Secrets Out-of-Band (Never Commit Credentials)
Create the namespace and `arda-platform-secrets` Secret pointing at your **local/dev** Neon endpoints:

```bash
kubectl create namespace arda --dry-run=client -o yaml | kubectl apply -f -

PRODUCER_SECRET="arda-producer-secret-local-dev"
PRODUCER_SECRETS_JSON="{\"arda.human-review-service\":{\"v1\":\"${PRODUCER_SECRET}\"},\"arda.gateway.review-worker\":{\"v1\":\"${PRODUCER_SECRET}\"},\"arda.workflow-engine\":{\"v1\":\"${PRODUCER_SECRET}\"}}"

kubectl -n arda delete secret arda-platform-secrets --ignore-not-found
kubectl -n arda create secret generic arda-platform-secrets \
  --from-literal=DATABASE_URL="postgres://<user>:<pass>@<core-pooler-host>/arda?sslmode=require" \
  --from-literal=DATABASE_DIRECT_URL="postgres://<user>:<pass>@<core-direct-host>/arda?sslmode=require" \
  --from-literal=RELIABILITY_DATABASE_URL="postgres://<user>:<pass>@<rel-pooler-host>/arda_reliability?sslmode=require" \
  --from-literal=RELIABILITY_DATABASE_DIRECT_URL="postgres://<user>:<pass>@<rel-direct-host>/arda_reliability?sslmode=require" \
  --from-literal=TEMPORAL_POSTGRES_HOST="<temporal-direct-host>" \
  --from-literal=TEMPORAL_POSTGRES_PORT="5432" \
  --from-literal=TEMPORAL_POSTGRES_USER="<temporal-user>" \
  --from-literal=TEMPORAL_POSTGRES_PASSWORD="<temporal-pass>" \
  --from-literal=JWT_SECRET="local-k3d-dev-jwt-secret-change-in-production" \
  --from-literal=REDPANDA_PRODUCER_SECRET="${PRODUCER_SECRET}" \
  --from-literal=REDPANDA_PRODUCER_SECRETS="${PRODUCER_SECRETS_JSON}" \
  --from-literal=VAULT_TOKEN="root" \
  --from-literal=ADMIN_EMAIL="superadmin@arda.security" \
  --from-literal=ADMIN_PASSWORD="<choose-local-admin-password>" \
  --from-literal=ADMIN_TENANT="ARDA Local" \
  --from-literal=MAILTRAP_USER="" \
  --from-literal=MAILTRAP_PASS=""
```

*(Alternatively, keep an ignored `values-secrets.local.yaml` with `secrets.create: true` and pass `-f values-secrets.local.yaml`.)*

## 4. Deploy via Helm
```bash
helm upgrade --install arda deployments/helm/arda-platform \
  --namespace arda --create-namespace \
  -f deployments/helm/arda-platform/values-local.yaml \
  --wait --timeout 10m
```

## 5. Cloud (`values-k3s.yaml`) AWS RDS CA Bundle
For AWS RDS Temporal persistence (`temporal.persistence.tls.caBundleConfigMap: arda-rds-ca`), create the CA ConfigMap once in the cluster namespace:
```bash
curl -fsSL -o /tmp/global-bundle.pem https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
kubectl -n arda create configmap arda-rds-ca --from-file=global-bundle.pem=/tmp/global-bundle.pem
```

## 6. Access Endpoints
- **API Gateway**: `http://api.arda.localhost:8080/healthz` (or `kubectl -n arda port-forward svc/arda-gateway 8000:8000`)
- **Temporal Web UI**: `http://temporal.arda.localhost:8080`
- **Local Frontend (Vercel / Vite)**: Point `VITE_API_BASE_URL=http://api.arda.localhost:8080/api/v1` (or `http://localhost:8000/api/v1` via port-forward).

## 7. Teardown
```bash
helm uninstall arda -n arda
k3d cluster delete arda-local
```
