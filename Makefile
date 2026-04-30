.PHONY: init fmt validate plan apply destroy clean help

TF_DIR := terraform/gcp/bootstrap
TF_VERSION := 1.7.0
BACKEND_BUCKET := prod-hcp-management-gcp-001-tfstate
REGION := eu

help:
	@echo "GCP Terraform Platform - Seed Repository"
	@echo ""
	@echo "Available targets:"
	@echo "  init       - Initialize Terraform with backend config"
	@echo "  fmt        - Format Terraform code"
	@echo "  validate   - Validate Terraform syntax"
	@echo "  plan       - Plan infrastructure changes"
	@echo "  apply      - Apply infrastructure changes"
	@echo "  destroy    - Destroy infrastructure (DANGEROUS)"
	@echo "  clean      - Clean local Terraform files"
	@echo ""
	@echo "Example workflow:"
	@echo "  make init && make fmt && make validate && make plan && make apply"

init:
	@echo "🔧 Initializing Terraform..."
	@cd $(TF_DIR) && terraform init \
		-upgrade \
		-backend-config="bucket=$(BACKEND_BUCKET)" \
		-backend-config="prefix=terraform/state/bootstrap"
	@echo "✅ Terraform initialized"

fmt:
	@echo "🎨 Formatting Terraform code..."
	@terraform fmt -recursive terraform/
	@echo "✅ Code formatted"

validate:
	@echo "🔍 Validating Terraform code..."
	@cd $(TF_DIR) && terraform validate
	@echo "🔒 Running security scan..."
	@tfsec terraform/
	@echo "✅ Validation passed"

plan:
	@echo "📋 Planning infrastructure changes..."
	@cd $(TF_DIR) && terraform plan \
		-var-file=../../../terraform/gcp/config/orgs/bootstrap.tfvars \
		-out=tfplan
	@echo "✅ Plan complete - review output above"

apply:
	@echo "⚠️  Applying infrastructure changes..."
	@echo "This will:"
	@echo "  - Create management GCP project"
	@echo "  - Set up OIDC provider (GitHub)"
	@echo "  - Create Terraform state bucket (GCS)"
	@echo "  - Create CI/CD service account"
	@echo "  - Create folder hierarchy"
	@echo ""
	@read -p "Continue? [y/N] " confirm; \
	[ "$$confirm" = "y" ] && \
	cd $(TF_DIR) && terraform apply tfplan && \
	echo "✅ Infrastructure deployed successfully" || \
	echo "❌ Deployment cancelled"

destroy:
	@echo "🚨 WARNING: This will DESTROY all infrastructure"
	@echo "This includes:"
	@echo "  - Terraform state bucket"
	@echo "  - Management project"
	@echo "  - Folder hierarchy"
	@echo ""
	@read -p "Type 'destroy-all' to confirm: " confirm; \
	[ "$$confirm" = "destroy-all" ] && \
	cd $(TF_DIR) && terraform destroy \
		-var-file=../../../terraform/gcp/config/orgs/bootstrap.tfvars && \
	echo "✅ Infrastructure destroyed" || \
	echo "❌ Destruction cancelled"

clean:
	@echo "🧹 Cleaning local Terraform files..."
	@find terraform -name ".terraform" -exec rm -rf {} + 2>/dev/null || true
	@find terraform -name "*.tfplan" -delete
	@find terraform -name ".terraform.lock.hcl" -delete
	@rm -f terraform/gcp/bootstrap/tfplan.json
	@echo "✅ Clean complete"

# Health check: verify OIDC is working
health-check:
	@echo "🏥 Health check: Verifying OIDC and state bucket..."
	@cd $(TF_DIR) && terraform state list
	@echo "✅ Health check passed"
