output "management_project_id" {
  description = "Management project ID"
  value       = google_project.management.project_id
}

output "management_project_number" {
  description = "Management project number (needed for WIF)"
  value       = google_project.management.number
}

output "tfstate_bucket_name" {
  description = "Terraform state bucket name"
  value       = google_storage_bucket.tfstate.name
}

output "workload_identity_provider" {
  description = "Workload Identity Provider resource name (for GitHub Actions) - created via gcloud"
  value       = local.workload_identity_provider
  # Format: projects/{PROJECT_NUMBER}/locations/{LOCATION}/workloadIdentityPools/{POOL}/providers/{PROVIDER}
}

output "cicd_service_account_email" {
  description = "CI/CD service account email (for GitHub Actions)"
  value       = google_service_account.cicd_project_builder.email
}

output "github_actions_secrets" {
  description = "Secrets to add to GitHub repo"
  value = {
    WORKLOAD_IDENTITY_PROVIDER = local.workload_identity_provider
    SERVICE_ACCOUNT_EMAIL      = google_service_account.cicd_project_builder.email
  }
  sensitive = false
}

output "folders" {
  description = "Created folder structure"
  value = {
    security         = google_folder.security.name
    infrastructure   = google_folder.infrastructure.name
    workloads        = google_folder.workloads.name
    workloads_prod   = google_folder.workloads_prod.name
    workloads_staging = google_folder.workloads_staging.name
    workloads_dev    = google_folder.workloads_dev.name
  }
}
