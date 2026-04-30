# GCP Terraform Platform — Phase 0 Deployment Guide

**Status:** Seed Repository Complete | Pending GCP Organization Access

---

## Current State

✅ **Completed:**
- Terraform bootstrap configuration (main.tf, variables.tf, outputs.tf)
- Configuration management (terraform/gcp/config/orgs/bootstrap.tfvars)
- GitHub Actions workflows (terraform-plan.yml, terraform-apply.yml)
- CloudShell bootstrap script (scripts/bootstrap-cloudshell.sh)
- Comprehensive documentation
- Git repository initialized locally

⏳ **Pending:**
- GCP organization access verification
- Terraform provider OIDC resource compatibility fix
- GitHub repository creation
- GitHub Secrets configuration
- Initial infrastructure deployment

---

## Prerequisites

Before proceeding, you need:

1. **GCP Organization Access** — Must be organization owner or have:
   - `resourcemanager.folderCreator`
   - `resourcemanager.projectCreator`
   - `iam.securityAdmin`
   - `iam.workloadIdentityPoolAdmin`

2. **GitHub Access** — Organization admin for darkmothcreative

3. **Local Tools:**
   - `gcloud` CLI (authenticated)
   - `terraform` 1.7.0+
   - `git`

---

## Issue: Terraform Provider OIDC Resources

The `google_iam_workload_identity_pool` and related OIDC resources may not be available in terraform-google-provider v5.45.2 with the expected field names.

### Workaround: Use gcloud CLI for OIDC Setup

The bootstrap script (`scripts/bootstrap-cloudshell.sh`) creates these resources using gcloud commands, which is the recommended approach. These can be imported into Terraform state later.

### Fix: Update Terraform Configuration (Optional)

If you want to manage these resources with Terraform:

1. **Check provider documentation:** https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/iam_workload_identity_pool

2. **Update field names** in `terraform/gcp/bootstrap/main.tf` if provider version supports different names

3. **Use google-beta provider** if resources require beta features

---

## Deployment Path A: Local + GitHub Actions (Recommended)

### Step 1: Verify GCP Organization Access

```bash
# Check organization access
gcloud organizations list

# If empty, check project's parent
gcloud projects describe prod-hcp-management-gcp-001 --format="value(parent)"

# If you can access the organization:
gcloud resource-manager folders list --organization={ORG_ID}
```

### Step 2: Run Bootstrap Script

```bash
# From repo root
bash scripts/bootstrap-cloudshell.sh
```

**Output:** You'll receive:
- `WORKLOAD_IDENTITY_PROVIDER` — Full resource identifier
- `SERVICE_ACCOUNT_EMAIL` — CI/CD service account

### Step 3: Create GitHub Repository

```bash
# Create on GitHub: https://github.com/darkmothcreative/gcp-terraform-platform-gcp-org
# Then push this code:

git remote add origin https://github.com/darkmothcreative/gcp-terraform-platform-gcp-org.git
git push -u origin main
```

### Step 4: Add GitHub Secrets

**Location:** Settings → Secrets and variables → Actions

Add:
- `WORKLOAD_IDENTITY_PROVIDER` (from bootstrap output)
- `SERVICE_ACCOUNT_EMAIL` (from bootstrap output)
- `SLACK_WEBHOOK_URL` (optional, for notifications)

### Step 5: Verify OIDC Authentication

Create a PR to trigger `terraform-plan.yml`:

```bash
git checkout -b test/oidc-verification
# Make a trivial change, e.g., update README
git push origin test/oidc-verification
# Create PR, watch GitHub Actions for OIDC token exchange
```

Watch the workflow logs. You should see:
```
✅ Authenticated via OIDC
✅ Terraform plan successful
```

### Step 6: Deploy Infrastructure

```bash
# Merge PR to main
# This triggers terraform-apply.yml
# Requires "production" environment approval
```

---

## Deployment Path B: Manual Terraform (If OIDC Setup Incomplete)

```bash
# From repo root
make init          # Initialize with backend
make fmt           # Format code
make validate      # Validate syntax
make plan          # Plan infrastructure
make apply         # Apply (requires confirmation)
```

**Note:** Requires local GCP credentials with org-level permissions:
```bash
gcloud auth application-default login
gcloud config set project prod-hcp-management-gcp-001
```

---

## Troubleshooting

### "No organizations found" from bootstrap script

**Cause:** User isn't organization owner or doesn't have folder creation permissions.

**Fix:**
1. Verify you're organization owner: https://console.cloud.google.com/iam-admin/settings
2. Or grant yourself necessary roles from the organization level
3. Run: `gcloud organizations list`

If still empty, you may need to:
- Create a GCP organization (via GCP Console)
- Or work with the current project without organization-level resources

### Terraform provider error: "location argument not expected"

**Cause:** Provider version doesn't support OIDC resources as configured.

**Fix:**
1. Use gcloud CLI to create OIDC resources (recommended)
2. Then import into Terraform state:
   ```bash
   terraform import google_iam_workload_identity_pool.github \
     projects/{PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-actions-pool
   ```
3. Or update provider to latest version

### GitHub Actions OIDC auth fails: "attribute_condition validation failed"

**Cause:** GitHub Actions workflow running from different repository or organization.

**Check:** Verify `attribute_condition = "assertion.repository_owner == 'darkmothcreative'"` matches your GitHub org.

**Fix:** Update `terraform/gcp/bootstrap/main.tf` line 157 with correct org.

---

## Next Phase: Phase 1 (Baselines)

Once Phase 0 is complete:

1. Create `gcp-terraform-platform-gcp-baselines` repository
2. Deploy baseline resources (VPC, Cloud NAT, logging, monitoring)
3. Apply to all folders
4. Set up folder-level policies and constraints

See: `docs/PHASING_PLAN.md` (Phase 1 due 2026-05-15)

---

## Architecture Reference

Complete architecture documentation: [GCP Enterprise Estate Architecture](https://darkmothcreative.atlassian.net/wiki/spaces/hoadcloudp/pages/16449538)

---

**Status:** Phase 0 Seed Repository Ready for Deployment  
**Last Updated:** 2026-04-29  
**Next Step:** Verify GCP organization access and run bootstrap script
