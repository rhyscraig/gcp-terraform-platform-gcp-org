#!/bin/bash
# ============================================================
# GCP CloudShell Bootstrap Script
# One-time setup for GCP Organization
#
# Purpose:
#   - Creates initial OIDC provider
#   - Creates Terraform state bucket
#   - Creates CI/CD service account
#   - Outputs secrets for GitHub Actions
#
# Usage:
#   1. Open GCP CloudShell (AWS Console → CloudShell)
#   2. git clone https://github.com/darkmothcreative/gcp-terraform-platform-gcp-org.git
#   3. cd gcp-terraform-platform-gcp-org
#   4. bash scripts/bootstrap-cloudshell.sh
# ============================================================

set -e

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

log_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

log_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

log_error() {
    echo -e "${RED}❌ $1${NC}"
}

# ============================================================
# Step 1: Validate CloudShell Environment
# ============================================================

log_info "Validating CloudShell environment..."

if ! command -v gcloud &> /dev/null; then
    log_error "gcloud CLI not found. Run in GCP CloudShell."
    exit 1
fi

if ! command -v terraform &> /dev/null; then
    log_warning "Terraform not found. Installing..."
    curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo apt-key add -
    sudo apt-add-repository "deb [arch=amd64] https://apt.releases.hashicorp.com $(lsb_release -cs) main"
    sudo apt-get update && sudo apt-get install -y terraform
fi

log_success "Environment validated"

# ============================================================
# Step 2: Get Organization Details
# ============================================================

log_info "Getting GCP Organization details..."

ORG_ID=$(gcloud organizations list --format="value(id)" | head -1)
if [ -z "$ORG_ID" ]; then
    log_error "No organizations found. Ensure you're the org owner."
    exit 1
fi

BILLING_ACCOUNT=$(gcloud billing accounts list --format="value(name)" | head -1)
if [ -z "$BILLING_ACCOUNT" ]; then
    log_error "No billing accounts found."
    exit 1
fi

# Extract billing account ID from full name (e.g., "billingAccounts/01A559-D56D40-559BBC")
BILLING_ACCOUNT_ID=$(echo "$BILLING_ACCOUNT" | sed 's/.*\///')

log_success "Organization ID: $ORG_ID"
log_success "Billing Account: $BILLING_ACCOUNT_ID"

# ============================================================
# Step 3: Create/Enable Required APIs
# ============================================================

log_info "Enabling required APIs..."

for api in \
    cloudresourcemanager.googleapis.com \
    iam.googleapis.com \
    iamcredentials.googleapis.com \
    sts.googleapis.com \
    storage-api.googleapis.com \
    servicemanagement.googleapis.com \
    serviceusage.googleapis.com \
    cloudkms.googleapis.com \
    compute.googleapis.com; do

    gcloud services enable "$api" --organization="$ORG_ID" --quiet || true
done

log_success "APIs enabled"

# ============================================================
# Step 4: Create Management Project
# ============================================================

log_info "Creating management project..."

PROJECT_ID="prod-hcp-management-gcp-001"

# Check if project already exists
if gcloud projects describe "$PROJECT_ID" &>/dev/null; then
    log_warning "Project $PROJECT_ID already exists"
    PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")
else
    gcloud projects create "$PROJECT_ID" \
        --organization="$ORG_ID" \
        --name="prod-hcp-management-gcp-001" \
        --set-as-default

    PROJECT_NUMBER=$(gcloud projects describe "$PROJECT_ID" --format="value(projectNumber)")

    # Link billing account
    gcloud billing projects link "$PROJECT_ID" \
        --billing-account="$BILLING_ACCOUNT_ID"
fi

log_success "Project: $PROJECT_ID (Number: $PROJECT_NUMBER)"

# ============================================================
# Step 5: Create GCS Bucket for Terraform State
# ============================================================

log_info "Creating GCS bucket for Terraform state..."

STATE_BUCKET="prod-hcp-management-gcp-001-tfstate"

if gsutil ls -b "gs://$STATE_BUCKET" &>/dev/null; then
    log_warning "Bucket $STATE_BUCKET already exists"
else
    gsutil mb -p "$PROJECT_ID" -l eu "gs://$STATE_BUCKET"
    gsutil versioning set on "gs://$STATE_BUCKET"
    gsutil uniformbucketlevelaccess set on "gs://$STATE_BUCKET"
fi

log_success "State bucket: gs://$STATE_BUCKET"

# ============================================================
# Step 6: Create KMS Key for Encryption
# ============================================================

log_info "Creating KMS key for state encryption..."

gcloud kms keyrings create prod-hcp-gcp-terraform-keyring \
    --location=eu \
    --project="$PROJECT_ID" || true

gcloud kms keys create prod-hcp-gcp-terraform-key \
    --location=eu \
    --keyring=prod-hcp-gcp-terraform-keyring \
    --purpose=encryption \
    --project="$PROJECT_ID" || true

KMS_KEY=$(gcloud kms keys describe prod-hcp-gcp-terraform-key \
    --location=eu \
    --keyring=prod-hcp-gcp-terraform-keyring \
    --project="$PROJECT_ID" \
    --format="value(name)")

log_success "KMS key created: $KMS_KEY"

# ============================================================
# Step 7: Create Workload Identity Federation (OIDC)
# ============================================================

log_info "Creating Workload Identity Federation pool..."

gcloud iam workload-identity-pools create github-actions-pool \
    --project="$PROJECT_ID" \
    --location=global \
    --display-name="GitHub Actions Pool" || true

log_success "WIF pool created"

log_info "Creating OIDC provider for GitHub..."

gcloud iam workload-identity-pools providers create-oidc github-provider \
    --project="$PROJECT_ID" \
    --location=global \
    --workload-identity-pool=github-actions-pool \
    --display-name="GitHub Provider" \
    --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.environment=assertion.environment,attribute.owner=assertion.repository_owner" \
    --issuer-uri="https://token.actions.githubusercontent.com" \
    --attribute-condition="assertion.repository_owner == 'darkmothcreative'" || true

WIF_PROVIDER="projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/github-actions-pool/providers/github-provider"

log_success "OIDC provider created: $WIF_PROVIDER"

# ============================================================
# Step 8: Create CI/CD Service Account
# ============================================================

log_info "Creating CI/CD service account..."

SA_EMAIL="cicd-project-builder@${PROJECT_ID}.iam.gserviceaccount.com"

gcloud iam service-accounts create cicd-project-builder \
    --project="$PROJECT_ID" \
    --display-name="CI/CD Project Builder" \
    --description="Service account for GitHub Actions" || true

log_success "Service account: $SA_EMAIL"

# ============================================================
# Step 9: Grant Permissions
# ============================================================

log_info "Granting permissions to CI/CD service account..."

# Organization-level permissions
for role in \
    roles/resourcemanager.projectCreator \
    roles/billing.projectManager \
    roles/serviceusage.serviceUsageAdmin \
    roles/resourcemanager.projectIamAdmin \
    roles/iam.serviceAccountAdmin; do

    gcloud organizations add-iam-policy-binding "$ORG_ID" \
        --member="serviceAccount:$SA_EMAIL" \
        --role="$role" \
        --quiet || true
done

# State bucket access
gsutil iam ch "serviceAccount:$SA_EMAIL:objectAdmin" "gs://$STATE_BUCKET"

# Workload Identity User
gcloud iam service-accounts add-iam-policy-binding "$SA_EMAIL" \
    --project="$PROJECT_ID" \
    --role="roles/iam.workloadIdentityUser" \
    --member="principalSet://goog/subject/$WIF_PROVIDER" \
    --quiet || true

log_success "Permissions granted"

# ============================================================
# Step 10: Create Folder Structure
# ============================================================

log_info "Creating folder hierarchy..."

gcloud resource-manager folders create \
    --organization="$ORG_ID" \
    --display-name="Security" || true

gcloud resource-manager folders create \
    --organization="$ORG_ID" \
    --display-name="Infrastructure" || true

gcloud resource-manager folders create \
    --organization="$ORG_ID" \
    --display-name="Workloads" || true

log_success "Folder hierarchy created"

# ============================================================
# Step 11: Output Secrets for GitHub
# ============================================================

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}🎉 Bootstrap Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Add these secrets to GitHub Actions:"
echo ""
echo "Settings → Secrets and variables → Actions → New repository secret"
echo ""
echo -e "${YELLOW}WORKLOAD_IDENTITY_PROVIDER${NC}"
echo "$WIF_PROVIDER"
echo ""
echo -e "${YELLOW}SERVICE_ACCOUNT_EMAIL${NC}"
echo "$SA_EMAIL"
echo ""
echo -e "${GREEN}========================================${NC}"
echo "Next steps:"
echo "1. Add the above secrets to your GitHub repo"
echo "2. Run: terraform init -backend-config=\"bucket=$STATE_BUCKET\""
echo "3. Run: terraform import google_project.management $(gcloud projects describe $PROJECT_ID --format=\"value(projectNumber)\")"
echo "4. Run: terraform plan -var-file=terraform/gcp/config/orgs/bootstrap.tfvars"
echo "5. Run: terraform apply"
echo -e "${GREEN}========================================${NC}"
