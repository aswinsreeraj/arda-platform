data "oci_identity_availability_domains" "ads" {
  count          = var.enable_oci ? 1 : 0
  compartment_id = var.oci_tenancy_ocid
}

data "oci_core_images" "ubuntu_x86_64" {
  count                    = var.enable_oci ? 1 : 0
  compartment_id           = var.oci_compartment_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = var.oci_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

resource "oci_core_vcn" "arda" {
  count          = var.enable_oci ? 1 : 0
  compartment_id = var.oci_compartment_ocid
  cidr_blocks    = ["10.40.0.0/16"]
  display_name   = "${var.cluster_name}-oci-vcn"
  dns_label      = "ardak3s"
}

resource "oci_core_internet_gateway" "arda" {
  count          = var.enable_oci ? 1 : 0
  compartment_id = var.oci_compartment_ocid
  vcn_id         = oci_core_vcn.arda[0].id
  display_name   = "${var.cluster_name}-oci-igw"
  enabled        = true
}

resource "oci_core_route_table" "public" {
  count          = var.enable_oci ? 1 : 0
  compartment_id = var.oci_compartment_ocid
  vcn_id         = oci_core_vcn.arda[0].id
  display_name   = "${var.cluster_name}-oci-public-rt"

  route_rules {
    network_entity_id = oci_core_internet_gateway.arda[0].id
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
  }
}

resource "oci_core_security_list" "k3s_workers" {
  count          = var.enable_oci ? 1 : 0
  compartment_id = var.oci_compartment_ocid
  vcn_id         = oci_core_vcn.arda[0].id
  display_name   = "${var.cluster_name}-oci-workers-sl"

  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }

  ingress_security_rules {
    protocol = "6" # TCP
    source   = var.admin_cidr
    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    protocol = "17" # UDP WireGuard mesh
    source   = "0.0.0.0/0"
    udp_options {
      min = var.wireguard_port
      max = var.wireguard_port
    }
  }
}

resource "oci_core_subnet" "public" {
  count             = var.enable_oci ? 1 : 0
  compartment_id    = var.oci_compartment_ocid
  vcn_id            = oci_core_vcn.arda[0].id
  cidr_block        = "10.40.1.0/24"
  display_name      = "${var.cluster_name}-oci-public-subnet"
  dns_label         = "public"
  route_table_id    = oci_core_route_table.public[0].id
  security_list_ids = [oci_core_security_list.k3s_workers[0].id]
}

resource "oci_core_instance" "oracle_worker" {
  count               = var.enable_oci ? 2 : 0
  availability_domain = data.oci_identity_availability_domains.ads[0].availability_domains[0].name
  compartment_id      = var.oci_compartment_ocid
  display_name        = "${var.cluster_name}-oracle-worker-${count.index + 1}"
  shape               = var.oci_shape

  create_vnic_details {
    subnet_id        = oci_core_subnet.public[0].id
    assign_public_ip = true
  }

  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.ubuntu_x86_64[0].images[0].id
    boot_volume_size_in_gbs = 50
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
  }
}
