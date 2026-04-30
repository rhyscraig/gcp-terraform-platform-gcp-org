variable "organization_id" {
  description = "GCP Organization ID"
  type        = string
  # Example: "1045595480395"
}

variable "gcp_project_id" {
  description = "GCP Project ID for management/bootstrap resources"
  type        = string
  # Example: "prod-hcp-management-gcp-001"
}

variable "gcp_region" {
  description = "GCP default region"
  type        = string
  default     = "europe-west2"
}

variable "billing_account_id" {
  description = "GCP Billing Account ID"
  type        = string
  # Example: "01A559-D56D40-559BBC"
}

variable "github_organization" {
  description = "GitHub organization to trust for OIDC"
  type        = string
  default     = "darkmothcreative"
}
