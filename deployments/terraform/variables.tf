variable "cluster_name" {
  description = "Prefix applied to all ARDA cloud resources."
  type        = string
  default     = "arda-k3s"
}

variable "ssh_public_key" {
  description = "SSH public key installed on all multi-cloud K3s VMs (for Ansible/admin access)."
  type        = string
}

variable "ssh_private_key_path" {
  description = "Local path to the SSH private key used in the generated Ansible inventory."
  type        = string
  default     = "~/.ssh/id_ed25519"
}

variable "admin_cidr" {
  description = "Trusted CIDR allowed to SSH into cluster nodes (e.g. YOUR.PUBLIC.IP/32)."
  type        = string
}

variable "wireguard_port" {
  description = "UDP port for the WireGuard full mesh between all K3s nodes."
  type        = number
  default     = 51820
}

# --- Cloud Toggles ---
variable "enable_aws" {
  description = "Provision AWS EC2 nodes (K3s server + core worker)."
  type        = bool
  default     = true
}

variable "enable_rds_temporal" {
  description = "Provision AWS RDS PostgreSQL Free Tier instance for Temporal persistence."
  type        = bool
  default     = true
}

variable "enable_oci" {
  description = "Provision Oracle Cloud free-tier x86_64 worker VMs."
  type        = bool
  default     = true
}

variable "enable_gcp" {
  description = "Provision Google Cloud e2-micro x86_64 worker VM."
  type        = bool
  default     = true
}

# --- AWS Configuration ---
variable "aws_region" {
  description = "AWS region for the K3s control plane, core worker, and Temporal RDS."
  type        = string
  default     = "ap-southeast-1"
}

variable "aws_vpc_cidr" {
  description = "VPC CIDR block in AWS."
  type        = string
  default     = "10.30.0.0/16"
}

variable "aws_server_instance_type" {
  description = "EC2 instance type for AWS K3s server (control plane)."
  type        = string
  default     = "t3.small"

  validation {
    condition = contains([
      "t3.micro", "t3.small", "t8i.micro", "t8i.small", "c7i-flex.large", "m7i-flex.large"
    ], var.aws_server_instance_type)
    error_message = "Must be one of the validated x86_64 AWS instance types (t3.micro, t3.small, t8i.micro, t8i.small, c7i-flex.large, m7i-flex.large)."
  }
}

variable "aws_worker_instance_type" {
  description = "EC2 instance type for AWS K3s core worker."
  type        = string
  default     = "t3.small"

  validation {
    condition = contains([
      "t3.micro", "t3.small", "t8i.micro", "t8i.small", "c7i-flex.large", "m7i-flex.large"
    ], var.aws_worker_instance_type)
    error_message = "Must be one of the validated x86_64 AWS instance types."
  }
}

variable "aws_root_volume_gb" {
  description = "Root EBS gp3 volume size (GB) for AWS EC2 nodes."
  type        = number
  default     = 30
}

# --- AWS RDS Temporal Persistence ---
variable "rds_instance_class" {
  description = "RDS PostgreSQL instance class (db.t4g.micro or db.t3.micro for AWS Free Tier)."
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_engine_version" {
  description = "PostgreSQL engine version for Temporal RDS."
  type        = string
  default     = "16.11"
}

variable "rds_allocated_storage_gb" {
  description = "RDS storage in GB (20 GB max on AWS Free Tier)."
  type        = number
  default     = 20
}

variable "rds_db_name" {
  description = "Initial Temporal PostgreSQL database created on RDS."
  type        = string
  default     = "temporal"
}

variable "rds_master_username" {
  description = "RDS master username for Temporal."
  type        = string
  default     = "temporal_admin"
}

variable "rds_master_password" {
  description = "RDS master password (supply via TF_VAR_rds_master_password or local gitignored tfvars)."
  type        = string
  sensitive   = true
  default     = ""
}

# --- Oracle Cloud (OCI) Configuration ---
variable "oci_tenancy_ocid" {
  description = "OCI tenancy OCID."
  type        = string
  default     = ""
}

variable "oci_user_ocid" {
  description = "OCI user OCID."
  type        = string
  default     = ""
}

variable "oci_fingerprint" {
  description = "OCI API key fingerprint."
  type        = string
  default     = ""
}

variable "oci_private_key_path" {
  description = "Path to OCI API private key."
  type        = string
  default     = "~/.oci/oci_api_key.pem"
}

variable "oci_compartment_ocid" {
  description = "OCI compartment OCID where VMs will be created."
  type        = string
  default     = ""
}

variable "oci_region" {
  description = "OCI home/compute region."
  type        = string
  default     = "ap-hyderabad-1"
}

variable "oci_shape" {
  description = "OCI x86_64 always-free compute shape (ARM64 capacity excluded)."
  type        = string
  default     = "VM.Standard.E2.1.Micro"
}

# --- Google Cloud (GCP) Configuration ---
variable "gcp_project_id" {
  description = "GCP project ID."
  type        = string
  default     = ""
}

variable "gcp_region" {
  description = "GCP region (e2-micro always-free eligible US regions: us-west1, us-central1, us-east1)."
  type        = string
  default     = "us-central1"
}

variable "gcp_zone" {
  description = "GCP zone."
  type        = string
  default     = "us-central1-a"
}

variable "gcp_machine_type" {
  description = "GCP x86_64 machine type."
  type        = string
  default     = "e2-micro"
}
