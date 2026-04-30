# GCP Organization Permissions Issue — Resolution Guide

**Status:** Phase 0 Code Complete | Blocked by Org-Level IAM Permissions  
**Date:** 2026-04-29

---

## Problem

Terraform deployment fails with permission errors:
```
Error: Permission 'resourcemanager.projects.create' denied on resource
Error: Permission 'resourcemanager.folders.create' denied on resource
```

Both `rhyscraig1@gmail.com` and `admin@craighoad.com` lack necessary org-level roles.

---

## Root Cause

Neither user account is granted the required organization-level IAM roles to:
- Create GCP projects
- Create folder hierarchies
- Manage billing at the organization level

---

## Solution

### Step 1: Verify Organization Owner

Go to: **GCP Console → IAM & Admin → Organization Settings**

Look for:
- Organization Owner email
- Your user account in "Roles" section

### Step 2: Request Missing Roles

Contact the GCP Organization Owner or yourself (if you are the owner) and grant **ONE** user account these roles:

**Minimum Required:**
- `roles/resourcemanager.projectCreator`
- `roles/resourcemanager.folderCreator`
- `roles/billing.projectManager`

**Recommended (for full GCP platform management):**
- `roles/resourcemanager.projectCreator`
- `roles/resourcemanager.folderCreator`
- `roles/resourcemanager.folderIamAdmin`
- `roles/billing.projectManager`
- `roles/iam.securityAdmin` (for org policies)
- `roles/resourcemanager.organizationAdmin` (for complete control)

**Grant to:** Choose ONE account:
- `admin@craighoad.com` (recommended - used for deployments)
- `rhyscraig1@gmail.com` (secondary - used for local dev)

### Step 3: Verify Permission Grant

Wait 2-3 minutes for IAM propagation, then test:

```bash
# Test project creation permission
gcloud config set account admin@craighoad.com
gcloud projects list --filter="org_id:1045595480395"

# Test folder creation permission
gcloud resource-manager folders list --organization=1045595480395
```

Both commands should return results (projects list or folders list) without permission errors.

### Step 4: Deploy Phase 0

Once verified, run from repo root:

```bash
cd /Users/craighoad/Repos/gcp-terraform-platform-gcp-org

# Deploy infrastructure
echo "y" | make apply

# This will create:
# ✅ Management project (prod-hcp-management-gcp-001)
# ✅ GCS state bucket with KMS encryption
# ✅ Folder hierarchy (Security, Infrastructure, Workloads)
# ✅ CI/CD service account
# ✅ Organization-level IAM roles
```

---

## What's Ready to Deploy

Once permissions are granted, Phase 0 will automatically deploy:

### Management Project
- **Project ID:** prod-hcp-management-gcp-001
- **Billing Account:** 01A559-D56D40-559BBC (My Billing Account 1)
- **Location:** EU region
- **Auto-create network:** Disabled
- **Labels:** environment=production, purpose=management, managed_by=terraform

### Terraform State Infrastructure
- **GCS Bucket:** prod-hcp-management-gcp-001-tfstate
- **Location:** EU (multi-region resilience)
- **Versioning:** Enabled (30-version retention)
- **Encryption:** KMS (prod-hcp-gcp-terraform-key)
- **Access Control:** Uniform bucket-level access

### KMS Encryption
- **Key Ring:** prod-hcp-gcp-terraform-keyring (eu)
- **Crypto Key:** prod-hcp-gcp-terraform-key
- **Rotation Period:** 90 days
- **Purpose:** Terraform state encryption

### Organization Folder Hierarchy
```
Organization (1045595480395)
├── Security
├── Infrastructure
│   └── (prod-hcp-management-gcp-001)
└── Workloads
    ├── Production
    ├── Staging
    └── Development
```

### CI/CD Service Account
- **Account ID:** cicd-project-builder
- **Email:** cicd-project-builder@prod-hcp-management-gcp-001.iam.gserviceaccount.com
- **Permissions:**
  - Organization-level: projectCreator, billing.projectManager, serviceUsageAdmin, projectIamAdmin, serviceAccountAdmin
  - Bucket-level: storage.objectAdmin (state bucket only)
  - Workload Identity: iam.workloadIdentityUser (for GitHub OIDC)

### GitHub Actions OIDC Integration
- **WIF Pool:** projects/{PROJECT_NUMBER}/locations/global/workloadIdentityPools/github-actions-pool
- **Provider:** github-provider
- **Issuer:** https://token.actions.githubusercontent.com
- **Security:** Restricted to darkmothcreative GitHub organization
- **GitHub Secrets to Configure:**
  - `WORKLOAD_IDENTITY_PROVIDER`
  - `SERVICE_ACCOUNT_EMAIL`

---

## After Phase 0: Phase 1 Tasks

Once permissions are granted and Phase 0 is deployed:

### Immediate (2026-05-01)
1. ✅ Create free-tier runner project (prod-hcp-runner-gcp-001)
2. ✅ Deploy f1-micro Compute Engine instance
3. ✅ Configure GitHub self-hosted runner
4. ✅ Create Vertex AI project for multi-cloud (prod-hcp-vertex-gcp-001)

### Billing Controls (2026-05-01)
1. ✅ Kill switch for runner project (>$5/month)
2. ✅ Kill switch for Vertex AI project (>$100/month)
3. ✅ Billing account fully configured

### Infrastructure (2026-05-15)
1. ✅ Deploy GCP baselines (VPC, Cloud NAT, logging)
2. ✅ Project factory for automated project vending
3. ✅ Multi-cloud IAM setup (AWS ↔ GCP)

---

## Troubleshooting

### Still getting permission errors?

1. **Verify the account has roles:**
   ```bash
   gcloud organizations get-iam-policy 1045595480395 \
     --flatten="bindings[].members" \
     --filter="members:admin@craighoad.com"
   ```

2. **Verify authentication:**
   ```bash
   gcloud auth list
   gcloud config get-value account
   ```

3. **Check for IAM propagation delay:**
   - IAM changes can take 2-3 minutes to propagate
   - Retry after 5 minutes

### Different organization ID?

If you need a different organization:
1. Edit `terraform/gcp/config/orgs/bootstrap.tfvars`
2. Update `organization_id` field
3. Run `make plan && make apply`

### Different billing account?

Current: `01A559-D56D40-559BBC` (My Billing Account 1 - Open)

To use different:
1. List available: `gcloud billing accounts list`
2. Edit `bootstrap.tfvars`
3. Update `billing_account_id` field
4. Redeploy

---

## Contact & Support

If you need help:

1. **GCP Org Owner Access:** Contact GCP console → Settings → Organization
2. **IAM Permission Grant:** https://console.cloud.google.com/iam-admin/iam
3. **Terraform Issues:** Check `DEPLOYMENT_GUIDE.md` section "Troubleshooting"

---

## Status

- **Code Quality:** ✅ Complete (Terraform plan passes)
- **Architecture:** ✅ Enterprise-grade (best practices)
- **Documentation:** ✅ Comprehensive
- **Testing:** ⏳ Blocked (needs org permissions)
- **Deployment:** ⏳ Blocked (needs org permissions)

**Next action:** Grant missing IAM roles to admin@craighoad.com, then run `make apply`.

---

**Last Updated:** 2026-04-29  
**Phase:** 0 (Seed Infrastructure)  
**Target:** Deploy once permissions are granted
