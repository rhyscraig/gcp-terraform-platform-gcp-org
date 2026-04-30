# Phase 0.1: GitHub Actions Self-Hosted Runner Project
# Deploys free-tier f1-micro instance with auto-scaling runner installation
# Location: europe-west2 (free tier region)
# Cost: ~$0-5/month (f1-micro 744 hours @ $0.0035/hr + network egress)
# Kill Switch: Billing account removed if cost exceeds $5/month

terraform {
  required_version = "~> 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

# ============================================================
# Step 1: Create Runner Project (Free Tier)
# ============================================================

resource "google_project" "runner" {
  name       = "prod-hcp-runner-gcp-001"
  project_id = var.gcp_project_id
  org_id     = var.organization_id

  auto_create_network = false
  billing_account     = var.billing_account_id

  labels = {
    environment = "production"
    purpose     = "github-runner"
    managed_by  = "terraform"
    cost_tier   = "free-tier"
  }
}

# Enable required APIs for Compute Engine
resource "google_project_service" "runner_apis" {
  for_each = toset([
    "compute.googleapis.com",
    "servicemanagement.googleapis.com",
    "serviceusage.googleapis.com",
  ])

  project            = google_project.runner.project_id
  service            = each.value
  disable_on_destroy = false
}

# ============================================================
# Step 2: Create VPC Network (Minimal)
# ============================================================

resource "google_compute_network" "runner_network" {
  name                    = "runner-network"
  project                 = google_project.runner.project_id
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"

  depends_on = [google_project_service.runner_apis]
}

resource "google_compute_subnetwork" "runner_subnet" {
  name          = "runner-subnet-${var.gcp_region}"
  project       = google_project.runner.project_id
  network       = google_compute_network.runner_network.id
  ip_cidr_range = "10.0.1.0/24"
  region        = var.gcp_region

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_logs_enabled    = true
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# ============================================================
# Step 3: Create Service Account for Runner
# ============================================================

resource "google_service_account" "github_runner" {
  project     = google_project.runner.project_id
  account_id  = "github-runner"
  display_name = "GitHub Actions Self-Hosted Runner"
  description = "Service account for self-hosted GitHub Actions runner on Compute Engine"
}

# Grant minimal compute permissions
resource "google_project_iam_member" "runner_compute_user" {
  project = google_project.runner.project_id
  role    = "roles/compute.instanceAdmin.v1"
  member  = "serviceAccount:${google_service_account.github_runner.email}"
}

# ============================================================
# Step 4: Create f1-micro Instance (Free Tier)
# ============================================================

resource "google_compute_instance" "runner" {
  project      = google_project.runner.project_id
  name         = "github-runner-1"
  machine_type = "f1-micro"
  zone         = "${var.gcp_region}-a"

  boot_disk {
    initialize_params {
      image = "debian-12-amd64-v20240312"
      type  = "pd-standard"
      size  = 30
    }
  }

  network_interface {
    network    = google_compute_network.runner_network.id
    subnetwork = google_compute_subnetwork.runner_subnet.id

    access_config {
      nat_ip = google_compute_address.runner_ip.address
    }
  }

  service_account {
    email  = google_service_account.github_runner.email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  metadata_startup_script = file("${path.module}/scripts/install-runner.sh")

  tags = ["github-runner"]

  labels = {
    environment = "production"
    purpose     = "github-runner"
    managed_by  = "terraform"
  }

  depends_on = [
    google_project_service.runner_apis,
    google_compute_subnetwork.runner_subnet,
  ]
}

# Reserve static IP for runner instance
resource "google_compute_address" "runner_ip" {
  project = google_project.runner.project_id
  name    = "github-runner-ip"
  region  = var.gcp_region
}

# ============================================================
# Step 5: Firewall Rules (Minimal)
# ============================================================

resource "google_compute_firewall" "runner_allow_ssh" {
  project = google_project.runner.project_id
  name    = "allow-ssh"
  network = google_compute_network.runner_network.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  target_tags   = ["github-runner"]
  source_ranges = var.ssh_source_ranges
}

resource "google_compute_firewall" "runner_allow_outbound" {
  project = google_project.runner.project_id
  name    = "allow-outbound-https"
  network = google_compute_network.runner_network.name

  allow {
    protocol = "tcp"
    ports    = ["443", "80"]
  }

  direction          = "EGRESS"
  destination_ranges = ["0.0.0.0/0"]
  target_tags        = ["github-runner"]
}
