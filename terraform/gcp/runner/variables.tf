variable "organization_id" {
  type        = string
  description = "GCP Organization ID"
}

variable "gcp_project_id" {
  type        = string
  description = "GCP Project ID for runner project"
  default     = "prod-hcp-runner-gcp-001"
}

variable "gcp_region" {
  type        = string
  description = "GCP region for runner instance (free tier region)"
  default     = "europe-west2"
}

variable "billing_account_id" {
  type        = string
  description = "GCP Billing Account ID"
}

variable "github_organization" {
  type        = string
  description = "GitHub organization name"
  default     = "darkmothcreative"
}

variable "github_repository" {
  type        = string
  description = "GitHub repository name (for runner scope)"
  default     = "gcp-terraform-platform-gcp-org"
}

variable "github_token_secret_name" {
  type        = string
  description = "Google Secret Manager secret name for GitHub PAT"
  default     = "github-runner-token"
}

variable "ssh_source_ranges" {
  type        = list(string)
  description = "CIDR ranges allowed for SSH access to runner"
  default     = ["0.0.0.0/0"] # Configure as needed for security
}

variable "infrastructure_folder_id" {
  type        = string
  description = "GCP Infrastructure folder ID (from Phase 0)"
  default     = ""
}
