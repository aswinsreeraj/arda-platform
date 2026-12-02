# Multi-Cloud K3s Ansible Automation

Automates configuration of the WireGuard mesh, K3s cluster (`v1.37.2+k3s1`), `cert-manager` (`v1.21.3`), AWS RDS CA trust bundle (`ConfigMap/arda-rds-ca`), and Argo CD (`10.20.4`) across the Terraform-provisioned nodes.

## Prerequisites

1. Run Terraform first (`cd ../terraform && terraform apply`) so `deployments/ansible/inventory/hosts.ini` is generated (or copy `inventory/hosts.ini.example` to `inventory/hosts.ini`).
2. Install Ansible on your control machine:
   ```bash
   pip install ansible-core
   ```
3. Verify SSH reachability to all hosts:
   ```bash
   cd deployments/ansible
   ansible all -m ping
   ```

## Playbook Execution Order

Run all steps together:
```bash
ansible-playbook playbooks/site.yml
```

Or run step-by-step:

1. **Full-mesh WireGuard (`wg0`, `10.20.0.1`–`10.20.0.5`)**:
   ```bash
   ansible-playbook playbooks/01-wireguard.yml
   ```
   Generates per-node Curve25519 keys, configures `/etc/wireguard/wg0.conf` with `MTU=1420` and `PersistentKeepalive=25`, handles OCI host iptables rules, and tests mesh connectivity.

2. **K3s control plane & multi-cloud workers**:
   ```bash
   ansible-playbook playbooks/02-k3s-cluster.yml
   ```
   Binds K3s server (`10.20.0.1`) and Flannel VXLAN to `wg0`, locks ports `6443`, `8472/udp`, and `10250` to `wg0`, applies node labels and `NoSchedule` taints from `hosts.ini`, and fetches the kubeconfig to `deployments/ansible/.kube/k3s-multicloud.yaml` (gitignored).

3. **Platform operators & RDS TLS CA**:
   ```bash
   ansible-playbook playbooks/03-platform-bootstrap.yml
   ```
   Installs Helm `v4.3.0`, `cert-manager`, downloads `https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem` into `ConfigMap/arda-rds-ca` in namespace `arda`, and installs Argo CD pinned to `workload=core` with lean resource limits.

   To also apply the `ClusterIssuer` and `arda-platform` Argo CD `Application` immediately (only after customizing email/domain placeholders):
   ```bash
   ansible-playbook playbooks/03-platform-bootstrap.yml -e deploy_argocd_apps=true
   ```

## Accessing the Cluster

```bash
export KUBECONFIG="$(pwd)/.kube/k3s-multicloud.yaml"
kubectl get nodes -o wide
```

Note: `10.20.0.1:6443` is only reachable inside the WireGuard mesh unless you connect via SSH tunnel or add a local WireGuard peer to the mesh.
