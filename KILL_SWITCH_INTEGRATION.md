# Kill Switch Integration & Cost Protection

**Purpose**: Automated billing account removal when costs exceed thresholds  
**Status**: Design complete, ready for Phase 0.1+ implementation  
**Cost Targets**: Runner (\$5/month), Vertex AI (\$100/month)  
**Mechanism**: Reuse `gcp-terraform-solution-kill-switch` repository  

---

## Architecture Overview

```
Project Creation → Cost Monitoring → Kill Switch Trigger → Billing Account Removal
    ↓                    ↓                    ↓                      ↓
Phase 0.1: Runner    Cloud Monitoring   Exceeds \$5        Runner project
Phase 0.2: Vertex AI  Billing Alerts    Exceeds \$100      Vertex AI project
                      Monthly budget
```

---

## Kill Switch Mechanism

### How It Works

1. **Cost Monitoring**: Google Cloud's built-in billing export and Cloud Monitoring
2. **Threshold Detection**: Custom alerts when project costs exceed limits
3. **Trigger**: Cloud Function or Scheduler-triggered script
4. **Action**: Remove billing account from project (prevents further charges)
5. **Result**: Project can no longer incur charges (resources auto-stop)

### Existing Repository

**Repo**: `gcp-terraform-solution-kill-switch`  
**Status**: Exists, ready to repurpose  
**Integration**: Extend to handle runner & Vertex AI projects  

---

## Integration Steps

### Step 1: Enable Billing Export

```bash
gcloud billing budgets create \
  --billing-account=01A559-D56D40-559BBC \
  --display-name="Runner Project Budget" \
  --budget-amount=5 \
  --threshold-rule=percent=100 \
  --threshold-rule=percent=90

gcloud billing budgets create \
  --billing-account=01A559-D56D40-559BBC \
  --display-name="Vertex AI Project Budget" \
  --budget-amount=100 \
  --threshold-rule=percent=100 \
  --threshold-rule=percent=90
```

### Step 2: Create Cloud Function for Kill Switch

**Location**: `gcp-terraform-solution-kill-switch/functions/kill_switch.py`

```python
import functions_framework
from google.cloud import billing_v1
from google.cloud import monitoring_v3
import json

@functions_framework.cloud_event
def trigger_kill_switch(cloud_event):
    """
    Triggered when billing threshold exceeded.
    Removes billing account from project to prevent further charges.
    """
    
    # Parse alert details
    alert_data = cloud_event.data
    project_id = alert_data.get('project_id')
    threshold = alert_data.get('threshold')
    
    # Determine action based on threshold
    if 'runner' in project_id and threshold > 5:
        remove_billing_account(project_id)
        notify_user(f"Runner project exceeds \$5: {threshold}")
        
    elif 'vertex-ai' in project_id and threshold > 100:
        remove_billing_account(project_id)
        notify_user(f"Vertex AI project exceeds \$100: {threshold}")

def remove_billing_account(project_id):
    """Remove billing account from project (disables resource creation)"""
    client = billing_v1.CloudBillingClient()
    request = billing_v1.UpdateProjectBillingInfoRequest(
        name=f"projects/{project_id}",
        project_billing_info=billing_v1.ProjectBillingInfo(
            billing_account_name=""  # Empty = no billing
        )
    )
    response = client.update_project_billing_info(request=request)
    return response

def notify_user(message):
    """Send alert notification"""
    # Implement Slack, email, or Cloud Logging notification
    print(f"KILL SWITCH TRIGGERED: {message}")
```

### Step 3: Wire Up Terraform

In runner and Vertex AI projects' outputs:

```hcl
output "kill_switch_details" {
  value = {
    project_id       = google_project.runner.project_id
    billing_account  = var.billing_account_id
    threshold        = 5  # Runner
    trigger_function = "kill-switch-trigger"
    action           = "Remove billing account if cost > threshold"
  }
}
```

### Step 4: Create Monitoring Alert

```bash
gcloud alpha monitoring policies create \
  --notification-channels=CHANNEL_ID \
  --display-name="Runner Project Kill Switch Alert" \
  --condition-display-name="Cost > \$5" \
  --condition-threshold-value=5 \
  --condition-threshold-duration=60s
```

---

## Cost Protection Strategy

### Runner Project (\$5/month)

**Expected Cost**:
- f1-micro instance: ~\$2.50/month (744 hours × \$0.0035/hr)
- Network egress: ~\$1-2/month
- **Total**: ~\$3-4.50/month (buffer = \$0.50-1.50)

**Kill Switch Trigger**: \$5/month exceeded  
**Action**: Remove billing account → Instance stops → No more charges  

**Manual Recovery**:
```bash
gcloud billing projects link prod-hcp-runner-gcp-001 \
  --billing-account=01A559-D56D40-559BBC
# Instance restarts automatically
```

### Vertex AI Project (\$100/month)

**Expected Cost** (varies by usage):
- No compute running: ~\$0/month
- Model inference: ~\$0.01-0.10 per prediction
- Model training: ~\$1-50/month (varies by size)
- **Typical**: ~\$10-30/month

**Kill Switch Trigger**: \$100/month exceeded  
**Action**: Remove billing account → No more API calls  

**Manual Recovery**:
```bash
gcloud billing projects link prod-hcp-vertex-ai-gcp-001 \
  --billing-account=01A559-D56D40-559BBC
```

---

## Terraform Integration

### In runner/main.tf

Add output for kill switch:

```hcl
output "kill_switch_config" {
  value = {
    project_id      = google_project.runner.project_id
    threshold_usd   = 5
    action          = "Remove billing account"
    monitoring_url  = "https://console.cloud.google.com/monitoring/alertpolicies?project=${google_project.runner.project_id}"
  }
}
```

### In vertex-ai/main.tf

Add output for kill switch:

```hcl
output "kill_switch_config" {
  value = {
    project_id      = google_project.vertex_ai.project_id
    threshold_usd   = 100
    action          = "Remove billing account"
    monitoring_url  = "https://console.cloud.google.com/monitoring/alertpolicies?project=${google_project.vertex_ai.project_id}"
  }
}
```

---

## Implementation Timeline

| Phase | Component | Timeline | Blocker |
|-------|-----------|----------|---------|
| Phase 0.1 | Runner project + monitoring | Post Phase 0 | Permission grant |
| Phase 0.2 | Vertex AI project + monitoring | Post Phase 0.1 | Runner deployment |
| Phase 0.3 | Kill switch Cloud Function | Post Phase 0.2 | Both projects live |
| Phase 0.4 | Activate billing alerts | Post Phase 0.3 | Function deployed |

---

## Testing Kill Switch

### Test Runner Kill Switch (Safe)

```bash
# 1. Deploy runner project (Phase 0.1)
cd terraform/gcp/runner
terraform apply

# 2. Monitor costs for 7 days
# (costs should stay ~$3/month, well below $5)

# 3. Verify monitoring alert is working
gcloud monitoring policies list --project=prod-hcp-runner-gcp-001

# 4. Test manual billing removal (does NOT delete instance)
gcloud billing projects unlink prod-hcp-runner-gcp-001

# 5. Verify removal worked
gcloud billing projects describe prod-hcp-runner-gcp-001
# Output: billingAccountName = ""

# 6. Restore billing
gcloud billing projects link prod-hcp-runner-gcp-001 \
  --billing-account=01A559-D56D40-559BBC
```

### Test Vertex AI Kill Switch (Safe)

Same procedure with Vertex AI project, but threshold is \$100 (more buffer).

---

## Multi-Cloud Integration (AWS-GCP)

### Architecture

```
AWS IAM Role (STS)
        ↓
GCP Workload Identity (OIDC)
        ↓
Cross-Cloud Service Account
        ↓
Vertex AI + AWS Compute
```

### AWS-GCP IAM Bridge

**In Vertex AI Project**:
- Workload Identity Pool: `aws-pool`
- OIDC Provider: `aws-provider`
- Trust relationship: AWS account → GCP service account

**In AWS Account**:
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::AWS_ACCOUNT:oidc-provider/iam.googleapis.com/projects/VERTEX_AI_PROJECT_NUMBER/locations/global/workloadIdentityPools/aws-pool/providers/aws-provider"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "iam.googleapis.com/projects/VERTEX_AI_PROJECT_NUMBER/locations/global/workloadIdentityPools/aws-pool/providers/aws-provider:aud": "sts.amazonaws.com"
        }
      }
    }
  ]
}
```

### Usage

Multi-cloud deployments can now:
1. Deploy Vertex AI models in GCP
2. Use AWS Lambda to invoke models
3. Return results to AWS infrastructure
4. Single IAM federation for all operations

---

## Cost Projection (Phase 0 + Phase 0.1 + Phase 0.2)

| Component | Monthly Cost | Kill Switch | Total/Month |
|-----------|--------------|-------------|------------|
| **Phase 0**: Management | \$1-2 | None | \$1-2 |
| **Phase 0.1**: Runner | \$3-5 | \$5 | \$3-5 |
| **Phase 0.2**: Vertex AI | \$10-30 | \$100 | \$10-30 |
| **TOTAL PROTECTED** | | | **\$14-37/month** |

**With Kill Switches**: Max \$37/month (runner capped at \$5, Vertex AI at \$100)  
**Without Kill Switches**: Unlimited (unbounded API calls, compute)

---

## Monitoring Dashboard

Create custom monitoring dashboard:

```bash
gcloud monitoring dashboards create --config-from-file=- << 'EOF'
{
  "displayName": "Phase 0 Cost & Health Dashboard",
  "gridLayout": {
    "widgets": [
      {
        "title": "Runner Project Daily Cost",
        "xyChart": {
          "dataSets": [{
            "timeSeriesQuery": {
              "timeSeriesFilter": {
                "filter": "resource.type=\"gce_instance\" AND resource.labels.project_id=\"prod-hcp-runner-gcp-001\""
              }
            }
          }]
        }
      },
      {
        "title": "Vertex AI Project Daily Cost",
        "xyChart": {
          "dataSets": [{
            "timeSeriesQuery": {
              "timeSeriesFilter": {
                "filter": "resource.type=\"api\" AND resource.labels.project_id=\"prod-hcp-vertex-ai-gcp-001\""
              }
            }
          }]
        }
      }
    ]
  }
}
EOF
```

---

## Escalation Plan

If kill switch triggers:

1. **Check**: `gcloud billing projects describe PROJECT_ID`
2. **Understand**: Why did costs exceed threshold?
3. **Fix**: Optimize resources or adjust thresholds
4. **Re-enable**: `gcloud billing projects link PROJECT_ID --billing-account=ID`
5. **Update**: Terraform to prevent recurrence

---

## Next Steps

1. ✅ Phase 0 deploys (management project)
2. ✅ Phase 0.1 deploys (runner project)
3. ✅ Phase 0.2 deploys (Vertex AI project)
4. ⏳ Deploy kill switch function (Cloud Function)
5. ⏳ Wire up billing alerts (Cloud Monitoring)
6. ⏳ Test kill switches (safe, monitored)
7. ⏳ Enable auto-recovery (if needed)

---

**Status**: Design complete, ready for implementation after Phase 0  
**Responsibility**: Automated (Cloud Monitoring + Cloud Function)  
**Effort**: ~2 hours to wire up after Phase 0.2 deployed  
**Risk**: Low (non-destructive, reversible)  
**Benefit**: Unlimited free tier usage with automatic cost ceiling
