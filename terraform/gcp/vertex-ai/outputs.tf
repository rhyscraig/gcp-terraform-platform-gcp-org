output "vertex_ai_project_id" {
  description = "Vertex AI project ID"
  value       = google_project.vertex_ai.project_id
}

output "vertex_ai_project_number" {
  description = "Vertex AI project number"
  value       = google_project.vertex_ai.number
}

output "multi_cloud_service_account_email" {
  description = "Multi-cloud integration service account"
  value       = google_service_account.multi_cloud.email
}

output "aws_workload_identity_pool_name" {
  description = "AWS Workload Identity Pool resource name"
  value       = google_iam_workload_identity_pool.aws_pool.name
}

output "aws_workload_identity_provider_name" {
  description = "AWS OIDC Provider resource name"
  value       = google_iam_workload_identity_pool_provider.aws_provider.name
}

output "container_registry_bucket" {
  description = "Container image registry bucket"
  value       = google_storage_bucket.vertex_ai_container_registry.name
}

output "next_steps" {
  description = "Next steps for configuring multi-cloud services"
  value = {
    step_1 = "Configure AWS_ACCOUNT_ID in terraform variables"
    step_2 = "Create AWS IAM role that trusts this Workload Identity Pool"
    step_3 = "Deploy Vertex AI models or services as needed"
    step_4 = "Set up cost alerts and billing kill switch"
  }
}
