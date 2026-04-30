variable "organization_id" {
  type        = string
  description = "GCP Organization ID"
}

variable "gcp_project_id" {
  type        = string
  description = "GCP Project ID for Vertex AI project"
  default     = "prod-hcp-vertex-ai-gcp-001"
}

variable "gcp_region" {
  type        = string
  description = "GCP region"
  default     = "europe-west2"
}

variable "billing_account_id" {
  type        = string
  description = "GCP Billing Account ID"
}

variable "alert_email" {
  type        = string
  description = "Email address for cost alerts"
  default     = "admin@craighoad.com"
}

variable "aws_account_id" {
  type        = string
  description = "AWS Account ID for cross-cloud authentication"
  default     = ""
}
