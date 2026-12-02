locals {
  aws_server_ip = var.enable_aws ? aws_instance.k3s_server[0].public_ip : ""
  aws_worker_ip = var.enable_aws ? aws_instance.k3s_worker[0].public_ip : ""
  oci_1_ip      = var.enable_oci ? oci_core_instance.oracle_worker[0].public_ip : ""
  oci_2_ip      = var.enable_oci ? oci_core_instance.oracle_worker[1].public_ip : ""
  gcp_1_ip      = var.enable_gcp ? google_compute_instance.gcp_worker[0].network_interface[0].access_config[0].nat_ip : ""
}

resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory/hosts.ini"
  file_permission = "0600"
  content         = <<-EOT
[all:vars]
ansible_user=ubuntu
ansible_ssh_private_key_file=${var.ssh_private_key_path}
ansible_python_interpreter=/usr/bin/python3
wireguard_port=${var.wireguard_port}

[k3s_server]
%{if var.enable_aws~}
aws-server-1 ansible_host=${local.aws_server_ip} wg_ip=10.20.0.1 node_role=server cloud=aws
%{endif~}

[k3s_agents]
%{if var.enable_aws~}
aws-worker-1 ansible_host=${local.aws_worker_ip} wg_ip=10.20.0.2 node_role=agent cloud=aws k3s_node_labels="workload=core" k3s_node_taints=""
%{endif~}
%{if var.enable_oci~}
oracle-worker-1 ansible_host=${local.oci_1_ip} wg_ip=10.20.0.3 node_role=agent cloud=oci k3s_node_labels="workload=light" k3s_node_taints="workload=light:NoSchedule"
oracle-worker-2 ansible_host=${local.oci_2_ip} wg_ip=10.20.0.4 node_role=agent cloud=oci k3s_node_labels="workload=async" k3s_node_taints="workload=async:NoSchedule"
%{endif~}
%{if var.enable_gcp~}
gcp-worker-1 ansible_host=${local.gcp_1_ip} wg_ip=10.20.0.5 node_role=agent cloud=gcp k3s_node_labels="workload=experimental" k3s_node_taints="workload=experimental:NoSchedule"
%{endif~}

[k3s_cluster:children]
k3s_server
k3s_agents
EOT
}

output "wireguard_topology" {
  description = "Private WireGuard mesh IP allocation and public endpoints."
  value = {
    aws_k3s_server = { wg_ip = "10.20.0.1", public_ip = local.aws_server_ip }
    aws_worker     = { wg_ip = "10.20.0.2", public_ip = local.aws_worker_ip }
    oracle_worker1 = { wg_ip = "10.20.0.3", public_ip = local.oci_1_ip }
    oracle_worker2 = { wg_ip = "10.20.0.4", public_ip = local.oci_2_ip }
    gcp_worker1    = { wg_ip = "10.20.0.5", public_ip = local.gcp_1_ip }
  }
}

output "k3s_api_endpoint" {
  description = "Private K3s Kubernetes API endpoint reachable over WireGuard."
  value       = "https://10.20.0.1:6443"
}

output "temporal_rds_endpoint" {
  description = "Private AWS RDS PostgreSQL host and port for Temporal persistence."
  value = var.enable_aws && var.enable_rds_temporal ? {
    host     = aws_db_instance.temporal[0].address
    port     = aws_db_instance.temporal[0].port
    database = aws_db_instance.temporal[0].db_name
    username = aws_db_instance.temporal[0].username
  } : null
}
