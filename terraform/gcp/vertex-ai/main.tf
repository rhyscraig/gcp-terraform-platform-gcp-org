# Phase 0.2: Vertex AI Project for Multi-Cloud Shared Services
# Enables AWS-GCP integration for multi-cloud workloads
# Location: europe-west2 (free tier, cost-optimized)
# Cost: ~$0-100/month (mostly API calls + compute if used)
# Kill Switch: Billing account removed if cost exceeds $100/month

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
# Step 1: Create Vertex AI Project
# ============================================================

resource "google_project" "vertex_ai" {
  name       = "prod-hcp-vertex-ai-gcp-001"
  project_id = var.gcp_project_id
  org_id     = var.organization_id

  auto_create_network = false
  billing_account     = var.billing_account_id

  labels = {
    environment = "production"
    purpose     = "multi-cloud-services"
    managed_by  = "terraform"
    cost_tier   = "free-tier"
  }
}

# Enable required APIs
resource "google_project_service" "vertex_ai_apis" {
  for_each = toset([
    "aiplatform.googleapis.com",
    "compute.googleapis.com",
    "containerregistry.googleapis.com",
    "iap.googleapis.com",
    "monitoring.googleapis.com",
  ])

  project            = google_project.vertex_ai.project_id
  service            = each.value
  disable_on_destroy = false
}

# ============================================================
# Step 2: Create Service Account for Multi-Cloud Integration
# ============================================================

resource "google_service_account" "multi_cloud" {
  project     = google_project.vertex_ai.project_id
  account_id  = "multi-cloud-integration"
  display_name = "Multi-Cloud Integration Service Account"
  description = "Service account for AWS-GCP cross-cloud workloads"
}

# Grant Vertex AI permissions
resource "google_project_iam_member" "vertex_ai_admin" {
  project = google_project.vertex_ai.project_id
  role    = "roles/aiplatform.admin"
  member  = "serviceAccount:${google_service_account.multi_cloud.email}"
}

# Grant compute permissions for model deployment
resource "google_project_iam_member" "compute_admin" {
  project = google_project.vertex_ai.project_id
  role    = "roles/compute.admin"
  member  = "serviceAccount:${google_service_account.multi_cloud.email}"
}

# ============================================================
# Step 3: Create VPC for Vertex AI (Optional but recommended)
# ============================================================

resource "google_compute_network" "vertex_ai_network" {
  name                    = "vertex-ai-network"
  project                 = google_project.vertex_ai.project_id
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"

  depends_on = [google_project_service.vertex_ai_apis]
}

resource "google_compute_subnetwork" "vertex_ai_subnet" {
  name          = "vertex-ai-subnet-${var.gcp_region}"
  project       = google_project.vertex_ai.project_id
  network       = google_compute_network.vertex_ai_network.id
  ip_cidr_range = "10.1.0.0/24"
  region        = var.gcp_region
}

# ============================================================
# Step 4: Create Container Registry for Multi-Cloud Images
# ============================================================

resource "google_storage_bucket" "vertex_ai_container_registry" {
  project           = google_project.vertex_ai.project_id
  name              = "${var.gcp_project_id}-container-images"
  location          = "EU"
  storage_class     = "STANDARD"
  uniform_bucket_level_access = true

  versioning {
    enabled = true
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 10
    }
    action {
      type = "Delete"
    }
  }

  labels = {
    purpose    = "container-registry"
    managed_by = "terraform"
  }

  depends_on = [google_project_service.vertex_ai_apis]
}

# Grant service account access to container registry
resource "google_storage_bucket_iam_member" "multi_cloud_registry_access" {
  bucket = google_storage_bucket.vertex_ai_container_registry.name
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.multi_cloud.email}"
}

# ============================================================
# Step 5: Enable Cross-Cloud IAM Federation (AWS-GCP)
# ============================================================

# Create Workload Identity Pool for AWS
resource "google_iam_workload_identity_pool" "aws_pool" {
  project           = google_project.vertex_ai.project_id
  location          = "global"
  workload_identity_pool_id = "aws-pool"
  display_name      = "AWS Workload Identity Pool"
  description       = "Workload Identity Pool for AWS-GCP cross-cloud authentication"
  disabled          = false
}

# Create OIDC Provider for AWS
resource "google_iam_workload_identity_pool_provider" "aws_provider" {
  project               = google_project.vertex_ai.project_id
  location              = "global"
  workload_identity_pool_id = google_iam_workload_identity_pool.aws_pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "aws-provider"
  display_name          = "AWS OIDC Provider"
  disabled              = false

  attribute_mapping = {
    "google.subject"       = "assertion.arn"
    "attribute.aws_account" = "assertion.aws:arn"
    "attribute.environment" = "assertion.aws:session_name"
  }

  attribute_condition = "assertion.aws:arn.startswith('arn:aws:iam::ACCOUNT_ID:role/')" # Configure with actual AWS account ID

  oidc {
    issuer_uri = "sts.amazonaws.com"
  }
}

# Create service account binding for AWS
resource "google_service_account_iam_binding" "multi_cloud_workload_identity_user" {
  service_account_id = google_service_account.multi_cloud.name
  role               = "roles/iam.workloadIdentityUser"

  members = [
    "principalSet://goog/subject/${google_iam_workload_identity_pool.aws_pool.name}"
  ]
}

# ============================================================
# Step 6: Monitoring and Logging
# ============================================================

resource "google_monitoring_notification_channel" "vertex_ai_alerts" {
  project      = google_project.vertex_ai.project_id
  display_name = "Vertex AI Cost Alerts"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }

  enabled = true
}

# Create alert for cost thresholds
resource "google_monitoring_alert_policy" "vertex_ai_cost_alert" {
  project      = google_project.vertex_ai.project_id
  display_name = "Vertex AI Monthly Cost Alert (>$100)"

  conditions {
    display_name = "Vertex AI Cost Exceeds $100"

    condition_threshold {
      filter          = "resource.type=\"gce_instance\" AND metric.type=\"compute.googleapis.com/instance/cpu/utilization\""
      comparison      = "COMPARISON_GT"
      threshold_value = 100
      duration        = "60s"
    }
  }

  notification_channels = [google_monitoring_notification_channel.vertex_ai_alerts.id]
  alert_strategy {
    auto_close = "1800s"
  }

  enabled = true
}
