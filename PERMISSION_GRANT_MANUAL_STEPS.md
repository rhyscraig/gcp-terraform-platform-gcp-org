# CRITICAL: Manual Permission Grant Required — Phase 0 Blocker

**Status**: BLOCKED — Requires manual intervention by GCP Organization Owner  
**Date**: 2026-04-30  
**Blocker Type**: Organization-level IAM permissions  

---

## The Problem

All automated attempts to grant `admin@craighoad.com` organization-level permissions have failed:

### Attempt 1: gcloud CLI
```bash
gcloud organizations add-iam-policy-binding 1045595480395 \
  --member="user:admin@craighoad.com" \
  --role="roles/resourcemanager.projectCreator" \
  --quiet
```
**Result**: `There was a problem refreshing your current auth tokens: Reauthentication failed`

### Attempt 2: Terraform
```bash
terraform apply -var-file=../../../terraform/gcp/config/orgs/bootstrap.tfvars
```
**Result**: `Error retrieving IAM policy for organization "1045595480395": googleapi: Error 403: The caller does not have permission, forbidden`

### Attempt 3: Google Cloud Console
Navigate to: https://console.cloud.google.com/iam-admin/iam?organizationId=1045595480395  
**Result**: Blocked by mandatory 2-step verification (MFA) — cannot be automated

---

## Root Cause

`admin@craighoad.com` lacks the foundational organization-level permissions needed to:
- Read the current IAM policy
- Modify IAM role bindings
- Create projects and folders

**GCP Principle**: An account cannot grant itself permissions it does not have. This requires an organization owner or account with `roles/resourcemanager.organizationAdmin`.

---

## Solution: Manual Grant (5 Minutes)

### Step 1: Identify Organization Owner

The organization owner is the account that created the GCP organization. This is typically:
- The account used when initially setting up GCP
- The account with `roles/resourcemanager.organizationAdmin`

To check:
1. Open Google Cloud Console: https://console.cloud.google.com
2. Go to **IAM & Admin → Settings** (top navigation)
3. Look for **Organization Owner** section
4. Note the owner's email address

### Step 2: Switch to Organization Owner Account (If Different)

If the owner account is different from `admin@craighoad.com`:

```bash
gcloud config set account OWNER_EMAIL@example.com
gcloud auth login
```

You'll be prompted for MFA — use your phone/authenticator app to approve.

### Step 3: Grant Required Roles to admin@craighoad.com

**Option A: Using gcloud CLI (Recommended — 30 seconds)**

```bash
# Set the active account to the organization owner
gcloud config set account OWNER_EMAIL@example.com

# Grant all required roles
gcloud organizations add-iam-policy-binding 1045595480395 \
  --member="user:admin@craighoad.com" \
  --role="roles/resourcemanager.projectCreator"

gcloud organizations add-iam-policy-binding 1045595480395 \
  --member="user:admin@craighoad.com" \
  --role="roles/resourcemanager.folderCreator"

gcloud organizations add-iam-policy-binding 1045595480395 \
  --member="user:admin@craighoad.com" \
  --role="roles/billing.projectManager"

gcloud organizations add-iam-policy-binding 1045595480395 \
  --member="user:admin@craighoad.com" \
  --role="roles/resourcemanager.folderIamAdmin"

# Verify the grants
gcloud organizations get-iam-policy 1045595480395 \
  --flatten="bindings[].members" \
  --filter="members:admin@craighoad.com"
```

**Option B: Using Google Cloud Console (2 Minutes)**

1. Go to: https://console.cloud.google.com/iam-admin/iam?organizationId=1045595480395
2. Click **Grant Access** (top right)
3. Enter: `admin@craighoad.com`
4. Select roles:
   - `roles/resourcemanager.projectCreator`
   - `roles/resourcemanager.folderCreator`
   - `roles/billing.projectManager`
   - `roles/resourcemanager.folderIamAdmin` (optional but recommended)
5. Click **Save**

### Step 4: Verify Grants (30 seconds)

```bash
# Set account back to admin@craighoad.com
gcloud config set account admin@craighoad.com

# Verify you now have permissions
gcloud projects list --filter="org_id:1045595480395"
gcloud resource-manager folders list --organization=1045595480395
```

Both commands should return results without permission errors.

### Step 5: Resume Phase 0 Deployment

Once verified:

```bash
cd /Users/craighoad/Repos/gcp-terraform-platform-gcp-org/terraform/gcp/bootstrap

# Remove the temporary IAM file (already have the roles now)
rm iam-user-roles.tf

# Deploy Phase 0
terraform init -upgrade \
  -backend-config="bucket=prod-hcp-management-gcp-001-tfstate" \
  -backend-config="prefix=terraform/state/bootstrap"

terraform plan -var-file=../../../terraform/gcp/config/orgs/bootstrap.tfvars

echo "y" | terraform apply -var-file=../../../terraform/gcp/config/orgs/bootstrap.tfvars
```

---

## Escalation Path

If you **don't know the organization owner email**:

1. Check your GCP billing account: https://console.cloud.google.com/billing
2. Look for the organization associated with the billing account
3. Go to **Organization Settings** → **Organization Owner**
4. Or contact your GCP account manager

If you **are the organization owner** but forgot the password:
1. Use Google Account Recovery: https://accounts.google.com/signin/recovery
2. Once recovered, proceed with Step 2 above

If the **organization owner is unavailable**:
1. As a temporary workaround, create a **separate GCP organization** (free)
2. Deploy Phase 0 to the new organization
3. Migrate projects later if needed

---

## Timeline Impact

- **With manual grant**: 5-10 minutes to resolve
- **Deployment time**: ~8-12 minutes for Phase 0 to complete
- **Total time to runner project**: ~20-30 minutes

Once manual grant is complete, Phase 0 will deploy automatically with no further intervention needed.

---

## Files Ready for Deployment

Once permissions are granted, these files are ready to deploy:

- `terraform/gcp/bootstrap/main.tf` — Management project + OIDC setup
- `terraform/gcp/bootstrap/variables.tf` — Configuration variables
- `terraform/gcp/bootstrap/outputs.tf` — Outputs for GitHub Actions secrets
- `.github/workflows/terraform-plan.yml` — Plan workflow
- `.github/workflows/terraform-apply.yml` — Apply workflow
- `scripts/bootstrap-cloudshell.sh` — One-time OIDC bootstrap (alternative)
- `terraform/gcp/config/orgs/bootstrap.tfvars` — Pre-populated org config

**Next action**: Perform manual grant, then run deployment.

---

**Status**: Awaiting manual permission grant  
**Contact Point**: GCP Organization Owner  
**Estimated Resolution Time**: 5-10 minutes  
