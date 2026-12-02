resource "google_compute_network" "arda" {
  count                   = var.enable_gcp ? 1 : 0
  name                    = "${var.cluster_name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "public" {
  count         = var.enable_gcp ? 1 : 0
  name          = "${var.cluster_name}-subnet"
  ip_cidr_range = "10.50.1.0/24"
  region        = var.gcp_region
  network       = google_compute_network.arda[0].id
}

resource "google_compute_firewall" "ssh" {
  count         = var.enable_gcp ? 1 : 0
  name          = "${var.cluster_name}-allow-ssh"
  network       = google_compute_network.arda[0].name
  source_ranges = [var.admin_cidr]
  target_tags   = ["arda-k3s-worker"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_firewall" "wireguard" {
  count         = var.enable_gcp ? 1 : 0
  name          = "${var.cluster_name}-allow-wireguard"
  network       = google_compute_network.arda[0].name
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["arda-k3s-worker"]

  allow {
    protocol = "udp"
    ports    = [tostring(var.wireguard_port)]
  }
}

resource "google_compute_instance" "gcp_worker" {
  count        = var.enable_gcp ? 1 : 0
  name         = "${var.cluster_name}-gcp-worker-1"
  machine_type = var.gcp_machine_type
  zone         = var.gcp_zone
  tags         = ["arda-k3s-worker"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = 30
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.public[0].id
    access_config {} # Ephemeral public IP
  }

  metadata = {
    ssh-keys = "ubuntu:${var.ssh_public_key}"
  }
}
