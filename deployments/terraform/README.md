# ARDA Multi-Cloud Terraform Infrastructure

Provisions the multi-cloud compute nodes and dedicated Temporal PostgreSQL database:

| Provider | Resource | Role | Private WireGuard IP | Architecture / Sizing |
|---|---|---|---|---|
| **AWS** | EC2 1 | K3s Server | `10.20.0.1` | `t3.small` default (`m7i-flex.large` optional), x86_64 |
| **AWS** | EC2 2 | K3s Core Worker (`workload=core`) | `10.20.0.2` | `t3.small` default, x86_64 |
| **AWS** | RDS PostgreSQL | Temporal persistence (`temporal` & `temporal_visibility`) | VPC-private (`5432`) | `db.t4g.micro` Free Tier (`rds.force_ssl=1`, `20 GB`) |
| **OCI** | VM 1 & VM 2 | K3s Agents (`workload=light`, `workload=async`) | `10.20.0.3`, `10.20.0.4` | `VM.Standard.E2.1.Micro` (1/8 OCPU, 1 GB RAM, x86_64) |
| **GCP** | VM 1 | K3s Agent (`workload=experimental`) | `10.20.0.5` | `e2-micro` (1 GB RAM, x86_64) |

ARDA Core (`arda`) and Reliability (`arda_reliability` + `pgvector`) run on external **Neon PostgreSQL**, keeping stateful Postgres pods off the multi-cloud K3s nodes.

## Usage
```bash
cd deployments/terraform
cp terraform.tfvars.example terraform.tfvars
export TF_VAR_rds_master_password='<strong-password-at-least-12-chars>'

terraform init
terraform plan
terraform apply
```

Applying creates the gitignored Ansible inventory at `deployments/ansible/inventory/hosts.ini`.
