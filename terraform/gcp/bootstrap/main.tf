terraform {
  required_version = "~> 1.7"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 5.0"
    }
  }
  # Backend configured via -backend-config flags (no backend.tf file)
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

provider "google-beta" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

# Local values for outputs (WIF provider created via gcloud)
locals {
  workload_identity_provider = "projects/${google_project.management.number}/locations/global/workloadIdentityPools/github-actions-pool/providers/github-provider"
}

# ============================================================
# Step 1: Create Management Project (for state + OIDC)
# ============================================================

resource "google_project" "management" {
  name       = "prod-hcp-management-gcp-001"
  project_id = var.gcp_project_id
  org_id     = var.organization_id

  auto_create_network = false
  billing_account     = var.billing_account_id

  labels = {
    environment = "production"
    purpose     = "management"
    managed_by  = "terraform"
  }
}

# Enable required APIs
resource "google_project_service" "management_apis" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "storage-api.googleapis.com",
    "storage-component.googleapis.com",
    "servicemanagement.googleapis.com",
    "serviceusage.googleapis.com",
  ])

  project            = google_project.management.project_id
  service            = each.value
  disable_on_destroy = false
}

# ============================================================
# Step 2: Create GCS Bucket for Terraform State
# ============================================================

resource "google_storage_bucket" "tfstate" {
  project = google_project.management.project_id
  name    = "prod-hcp-management-gcp-001-tfstate"
  location = "EU"
  storage_class = "STANDARD"

  versioning {
    enabled = true
  }

  encryption {
    default_kms_key_name = google_kms_crypto_key.tfstate.id
  }

  # Lifecycle: keep 30 versions
  lifecycle_rule {
    condition {
      num_newer_versions = 30
    }
    action {
      type = "Delete"
    }
  }

  # Block public access
  uniform_bucket_level_access = true

  labels = {
    purpose    = "terraform-state"
    managed_by = "terraform"
  }

  depends_on = [
    google_project_service.management_apis,
    google_kms_crypto_key.tfstate
  ]
}

# ============================================================
# Step 3: Create KMS Key for State Encryption
# ============================================================

resource "google_kms_key_ring" "tfstate" {
  project  = google_project.management.project_id
  name     = "prod-hcp-gcp-terraform-keyring"
  location = "eu"

  depends_on = [google_project_service.management_apis]
}

resource "google_kms_crypto_key" "tfstate" {
  name           = "prod-hcp-gcp-terraform-key"
  key_ring       = google_kms_key_ring.tfstate.id
  rotation_period = "7776000s" # 90 days

  lifecycle {
    prevent_destroy = true
  }
}

# ============================================================
# Step 4: Workload Identity Federation (OIDC) — Created via gcloud
# ============================================================
# NOTE: OIDC resources are created via gcloud CLI in bootstrap script
# This avoids provider version compatibility issues with WIF resources
# The WIF pool and provider are created by scripts/bootstrap-cloudshell.sh
# and referenced via computed local value (see below)

# ============================================================
# Step 5: Create CI/CD Service Account (Minimal Permissions)
# ============================================================

resource "google_service_account" "cicd_project_builder" {
  project     = google_project.management.project_id
  account_id  = "cicd-project-builder"
  display_name = "CI/CD Project Builder"
  description = "Service account for GitHub Actions to create and manage GCP resources"
}

# Grant organization-level permissions (minimal)
resource "google_organization_iam_member" "cicd_project_creator" {
  org_id = var.organization_id
  role   = "roles/resourcemanager.projectCreator"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

resource "google_organization_iam_member" "cicd_billing_manager" {
  org_id = var.organization_id
  role   = "roles/billing.projectManager"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

resource "google_organization_iam_member" "cicd_service_usage_admin" {
  org_id = var.organization_id
  role   = "roles/serviceusage.serviceUsageAdmin"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

resource "google_organization_iam_member" "cicd_iam_admin" {
  org_id = var.organization_id
  role   = "roles/resourcemanager.projectIamAdmin"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

resource "google_organization_iam_member" "cicd_service_account_admin" {
  org_id = var.organization_id
  role   = "roles/iam.serviceAccountAdmin"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

# Grant Workload Identity Federation permission
resource "google_service_account_iam_binding" "cicd_workload_identity_user" {
  service_account_id = google_service_account.cicd_project_builder.name
  role               = "roles/iam.workloadIdentityUser"

  members = [
    "principalSet://goog/subject/${local.workload_identity_provider}"
  ]

  depends_on = [google_project_service.management_apis]
}

# Grant state bucket access (MINIMAL: this project only)
resource "google_storage_bucket_iam_member" "cicd_state_bucket_access" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.cicd_project_builder.email}"
}

# ============================================================
# Step 6: Organizational Structure (Folders)
# ============================================================

resource "google_folder" "security" {
  display_name = "Security"
  parent       = "organizations/${var.organization_id}"
}

resource "google_folder" "infrastructure" {
  display_name = "Infrastructure"
  parent       = "organizations/${var.organization_id}"
}

resource "google_folder" "workloads" {
  display_name = "Workloads"
  parent       = "organizations/${var.organization_id}"
}

resource "google_folder" "workloads_prod" {
  display_name = "Production"
  parent       = google_folder.workloads.name
}

resource "google_folder" "workloads_staging" {
  display_name = "Staging"
  parent       = google_folder.workloads.name
}

resource "google_folder" "workloads_dev" {
  display_name = "Development"
  parent       = google_folder.workloads.name
}
