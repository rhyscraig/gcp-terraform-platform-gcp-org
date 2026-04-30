# GCP Terraform Platform — Seed Repository

**Status:** v1.0.0 - Ready for Phase 0 Implementation  
**Purpose:** Create GCP Organization foundation: OIDC, Terraform state, service accounts, folder hierarchy

---

## Overview

This repository creates the foundational GCP infrastructure for your enterprise estate:

- ✅ **OIDC Provider** — GitHub Actions → GCP (zero secrets)
- ✅ **Terraform State Backend** — GCS bucket with encryption
- ✅ **CI/CD Service Account** — Minimal permissions (principle of least privilege)
- ✅ **Folder Hierarchy** — Security, Infrastructure, Workloads (mirrors AWS OUs)
- ✅ **Management Project** — Houses OIDC, state, and CI/CD infrastructure

---

## Quick Start (5 Steps)

### 1. Open CloudShell & Bootstrap

```bash
# Open GCP CloudShell (gcloud web UI)
gcloud cloud-shell ssh

# Clone this repo
git clone https://github.com/darkmothcreative/gcp-terraform-platform-gcp-org.git
cd gcp-terraform-platform-gcp-org

# Run bootstrap script (one-time setup)
bash scripts/bootstrap-cloudshell.sh
```

This script will:
- Create management project
- Set up GCS state bucket
- Create KMS key for encryption
- Create Workload Identity Federation (OIDC)
- Create CI/CD service account
- Create folder hierarchy

**Output:** You'll get secrets to add to GitHub Actions

### 2. Add GitHub Secrets

In your GitHub repo: **Settings → Secrets and variables → Actions**

Add:
- `WORKLOAD_IDENTITY_PROVIDER` — From bootstrap output
- `SERVICE_ACCOUNT_EMAIL` — From bootstrap output

### 3. Update Configuration

Edit `terraform/gcp/config/orgs/bootstrap.tfvars` with your values:

```hcl
organization_id      = "YOUR_ORG_ID"
gcp_project_id       = "prod-hcp-management-gcp-001"
billing_account_id   = "YOUR_BILLING_ACCOUNT_ID"
github_organization  = "darkmothcreative"
```

### 4. Deploy (Local)

```bash
# From repo root
make init      # Initialize with backend
make fmt       # Format code
make validate  # Security scan + validate
make plan      # Plan changes
make apply     # Apply infrastructure
```

### 5. Deploy (GitHub Actions)

```bash
git push origin main
# → GitHub Actions automatically runs terraform apply
```

---

## Architecture

### What Gets Created

```
GCP Organization (1045595480395)
│
├─ Folder: Security
├─ Folder: Infrastructure
│  └─ Project: prod-hcp-management-gcp-001
│     ├─ GCS Bucket: prod-hcp-management-gcp-001-tfstate (state)
│     ├─ KMS Key: prod-hcp-gcp-terraform-key (encryption)
│     ├─ Service Account: cicd-project-builder@... (CI/CD)
│     └─ Workload Identity Pool: github-actions-pool (OIDC)
│
└─ Folder: Workloads
   ├─ Folder: Production
   ├─ Folder: Staging
   └─ Folder: Development
```

### OIDC Flow

```
GitHub Actions Workflow
  ↓
  Requests OIDC token from GitHub
  ↓
  Sends token to GCP Workload Identity Federation
  ↓
  GCP verifies token signature + claims
  ↓
  Service account credentials returned (1-hour expiry)
  ↓
  Terraform uses credentials to create/update infrastructure
  ↓
  Credentials auto-expire
```

**Result:** Zero secrets stored in GitHub, full audit trail in Cloud Audit Logs

---

## Files & Structure

```
gcp-terraform-platform-gcp-org/
├── terraform/gcp/bootstrap/
│   ├── main.tf              # Organization, OIDC, state, service account
│   ├── variables.tf         # Input variables
│   ├── outputs.tf           # Outputs (for GitHub Actions setup)
│   └── (no backend.tf file) # Backend configured via -backend-config flags
├── terraform/gcp/config/orgs/
│   └── bootstrap.tfvars     # Configuration values (YOUR ORG ID, BILLING, etc.)
├── .github/workflows/
│   ├── terraform-plan.yml   # Plan on PR (secret-scan + tfsec + plan)
│   └── terraform-apply.yml  # Apply on main (requires approval)
├── scripts/
│   └── bootstrap-cloudshell.sh  # One-time CloudShell setup
├── Makefile                 # Local deployment (make init/plan/apply)
└── README.md                # This file
```

---

## Cost

**Free tier only:**
- GCP Project: $0
- GCS Bucket (state): $0
- KMS Key: $0
- Service Account: $0
- Workload Identity: $0

**Total: $0/month**

---

## Troubleshooting

### OIDC token validation failed

**Check:** GitHub repo is in `darkmothcreative` organization (attribute_condition validates this)

```bash
# Verify WIF provider
gcloud iam workload-identity-pools providers describe github-provider \
  --location=global \
  --workload-identity-pool=github-actions-pool \
  --project=prod-hcp-management-gcp-001
```

### State bucket not found

**Check:** Bucket name is `prod-hcp-management-gcp-001-tfstate`

```bash
gsutil ls gs://prod-hcp-management-gcp-001-tfstate/
```

### Service account doesn't have permissions

**Check:** Run bootstrap script to grant org-level roles

```bash
bash scripts/bootstrap-cloudshell.sh
```

---

## Next Steps

After Phase 0 is complete:

1. **Phase 1:** Create `gcp-terraform-platform-gcp-baselines` (VPC, Firewall, logging)
2. **Phase 2:** Create `gcp-terraform-platform-gcp-project-factory` (automated projects)
3. **Phase 3:** Create `gcp-terraform-platform-gcp-modules` (reusable modules)

See the full architecture: [GCP Enterprise Estate Architecture](https://darkmothcreative.atlassian.net/wiki/spaces/hoadcloudp/pages/16449538)

---

## Links

- 📖 **Full Architecture:** https://darkmothcreative.atlassian.net/wiki/spaces/hoadcloudp/pages/16449538
- 🔐 **Workload Identity Federation Docs:** https://cloud.google.com/docs/authentication/workload-identity-federation
- 🏗️ **Terraform GCP Provider:** https://registry.terraform.io/providers/hashicorp/google

---

**Status:** Ready for Phase 0 Implementation  
**Version:** 1.0.0  
**Last Updated:** 2026-04-29
