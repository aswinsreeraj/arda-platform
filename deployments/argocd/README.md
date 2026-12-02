# Argo CD GitOps Setup

Manages declarative deployment of [`deployments/helm/arda-platform`](../helm/arda-platform) with [`values-k3s.yaml`](../helm/arda-platform/values-k3s.yaml) onto the multi-cloud K3s cluster.

## Prerequisites

1. Infrastructure and operators are bootstrapped (`cert-manager`, `ConfigMap/arda-rds-ca`, and `argocd` installed by [`deployments/ansible/playbooks/03-platform-bootstrap.yml`](../ansible/playbooks/03-platform-bootstrap.yml)).
2. Update DNS A records for `api.arda.example.com` (and optionally `app.arda.example.com`, `temporal.arda.example.com`) to point at your AWS K3s node public IP(s) serving Traefik ports `80`/`443`, and update the ACME `email` in [`cluster-issuer.yaml`](./cluster-issuer.yaml) and hosts in [`values-k3s.yaml`](../helm/arda-platform/values-k3s.yaml).
3. Create the out-of-band Kubernetes Secret **`arda-platform-secrets`** in namespace `arda` **before** syncing the Argo CD Application (credentials are never stored in Git):

   ```bash
   export KUBECONFIG="$(pwd)/deployments/ansible/.kube/k3s-multicloud.yaml"

   PRODUCER_SECRET="<STRONG_RANDOM_HMAC_SECRET>"
   PRODUCER_SECRETS_JSON="{\"arda.human-review-service\":{\"v1\":\"${PRODUCER_SECRET}\"},\"arda.gateway.review-worker\":{\"v1\":\"${PRODUCER_SECRET}\"},\"arda.workflow-engine\":{\"v1\":\"${PRODUCER_SECRET}\"}}"

   kubectl create secret generic arda-platform-secrets \
     --namespace arda \
     --from-literal=DATABASE_URL="<NEON_CORE_POOLED_URL>" \
     --from-literal=DATABASE_DIRECT_URL="<NEON_CORE_DIRECT_URL>" \
     --from-literal=RELIABILITY_DATABASE_URL="<NEON_RELIABILITY_POOLED_URL>" \
     --from-literal=RELIABILITY_DATABASE_DIRECT_URL="<NEON_RELIABILITY_DIRECT_URL>" \
     --from-literal=TEMPORAL_POSTGRES_HOST="<RDS_ENDPOINT_HOST>" \
     --from-literal=TEMPORAL_POSTGRES_PORT="5432" \
     --from-literal=TEMPORAL_POSTGRES_USER="temporal" \
     --from-literal=TEMPORAL_POSTGRES_PASSWORD="<RDS_TEMPORAL_PASSWORD>" \
     --from-literal=JWT_SECRET="<RANDOM_64_HEX>" \
     --from-literal=REDPANDA_PRODUCER_SECRET="${PRODUCER_SECRET}" \
     --from-literal=REDPANDA_PRODUCER_SECRETS="${PRODUCER_SECRETS_JSON}" \
     --from-literal=VAULT_TOKEN="<VAULT_TOKEN>" \
     --from-literal=ADMIN_EMAIL="admin@arda.example.com" \
     --from-literal=ADMIN_PASSWORD="<STRONG_ADMIN_PASSWORD>" \
     --from-literal=ADMIN_TENANT="ARDA Cloud" \
     --from-literal=MAILTRAP_USER="" \
     --from-literal=MAILTRAP_PASS="" \
     --dry-run=client -o yaml | kubectl apply -f -
   ```

   Also ensure the `temporal_visibility` database exists on the AWS RDS PostgreSQL instance before Temporal starts (Terraform creates the initial `temporal` database; create `temporal_visibility` once from an admin host or temporary pod with `psql`, or temporarily enable `temporal.persistence.autoCreateDatabases: true` during initial bootstrap).

## Apply Manifests

```bash
kubectl apply -f deployments/argocd/cluster-issuer.yaml
kubectl apply -f deployments/argocd/arda-platform-app.yaml
```

## Accessing Argo CD

Retrieve the initial `admin` password and port-forward Argo CD over your WireGuard-accessible `KUBECONFIG`:

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d && echo
kubectl -n argocd port-forward svc/argocd-server 8443:80
```

Then open `http://localhost:8443` (note `server.insecure: true` in `03-platform-bootstrap.yml` terminates TLS cleanly behind port-forward or internal ingress) or inspect sync state via CLI:

```bash
kubectl -n argocd get application arda-platform -o wide
```
