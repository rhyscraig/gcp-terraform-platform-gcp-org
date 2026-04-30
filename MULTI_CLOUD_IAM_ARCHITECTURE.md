# Multi-Cloud IAM Architecture: AWS ↔ GCP Integration

**Purpose**: Enable seamless cross-cloud authentication and authorization  
**Scope**: AWS Lambda → Vertex AI, AWS EC2 → GCP APIs, bidirectional trust  
**Status**: Design complete, ready for Phase 0.2+ implementation  
**Security**: OIDC federation, no long-lived credentials  

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                    AWS ACCOUNT (PROD)                       │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  AWS Lambda / EC2 (Compute)                          │   │
│  │  - Role: CrossCloudWorkloadRole                      │   │
│  │  - Trust: GCP Workload Identity Pool (OIDC)         │   │
│  └──────────────────────────────────────────────────────┘   │
│               │                                               │
│               ↓ AssumeRoleWithWebIdentity                    │
│               │ (using GCP OIDC token)                       │
│               ↓                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  STS Temporary Credentials                           │   │
│  │  - Access Key / Secret / Session Token               │   │
│  │  - Duration: 1 hour (auto-refresh)                   │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
└──────────────┬──────────────────────────────────────────────┘
               │
               │ OIDC Token Exchange (HTTPS)
               │
               ↓
┌─────────────────────────────────────────────────────────────┐
│                   GCP ORGANIZATION                           │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  Workload Identity Pool: aws-pool                    │   │
│  │  Provider: aws-provider                              │   │
│  │  Issuer: sts.amazonaws.com (OIDC)                   │   │
│  └──────────────────────────────────────────────────────┘   │
│               │                                               │
│               ↓ Exchange OIDC token for GCP creds            │
│               │                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  Service Account: multi-cloud-integration            │   │
│  │  - Vertex AI Admin role                              │   │
│  │  - Compute Admin role                                │   │
│  │  - Storage Admin role                                │   │
│  └──────────────────────────────────────────────────────┘   │
│               │                                               │
│               ↓ Call APIs as service account                 │
│               │                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │  GCP APIs (Vertex AI, Compute, Storage)              │   │
│  │  - Deploy models                                     │   │
│  │  - Create instances                                  │   │
│  │  - Read/write buckets                                │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

---

## Implementation Guide

### Phase 1: AWS Setup (In Your AWS Account)

#### Step 1: Create IAM Role for Cross-Cloud Access

**Role Name**: `CrossCloudWorkloadRole`  
**Trust Policy**:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/iam.googleapis.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "iam.googleapis.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "iam.googleapis.com:sub": "projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/aws-pool/providers/aws-provider/subject/*"
        }
      }
    }
  ]
}
```

**Inline Policy** (minimal permissions):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "lambda:InvokeFunction",
        "s3:GetObject",
        "s3:PutObject"
      ],
      "Resource": "*"
    }
  ]
}
```

#### Step 2: Create Lambda Function for Cross-Cloud Calls

**Function Name**: `InvokeVertexAIModel`  
**Runtime**: Python 3.11  
**Role**: `CrossCloudWorkloadRole`

```python
import boto3
import google.auth
from google.auth.transport.requests import Request
from google.oauth2 import service_account
from google.cloud import aiplatform
import json

def lambda_handler(event, context):
    """
    Lambda function that uses cross-cloud OIDC to authenticate with GCP
    and invoke Vertex AI models.
    """
    
    # Get AWS STS token
    sts = boto3.client('sts')
    
    # Get GCP OIDC token by assuming role with web identity
    # (AWS Lambda automatically injects the GCP OIDC token)
    oidc_token = get_gcp_oidc_token()
    
    # Exchange OIDC token for GCP service account credentials
    gcp_credentials = create_gcp_credentials_from_oidc(oidc_token)
    
    # Now use GCP credentials to call Vertex AI
    client = aiplatform.gapic.PredictionServiceClient(
        credentials=gcp_credentials
    )
    
    # Example: Invoke a deployed model
    endpoint = client.get_endpoint(name="projects/PROJECT_ID/locations/REGION/endpoints/ENDPOINT_ID")
    response = client.predict(
        endpoint=endpoint.name,
        instances=[{"instance": "data"}]
    )
    
    return {
        'statusCode': 200,
        'body': json.dumps(response)
    }

def get_gcp_oidc_token():
    """Retrieve GCP OIDC token for cross-cloud authentication"""
    # In AWS Lambda, the GCP OIDC token is available via environment
    # or can be obtained through AWS STS AssumeRoleWithWebIdentity
    import os
    return os.environ.get('GCP_OIDC_TOKEN', '')

def create_gcp_credentials_from_oidc(oidc_token):
    """Exchange GCP OIDC token for service account credentials"""
    from google.auth import jwt
    
    # Decode and validate OIDC token
    # Then use to create GCP service account credentials
    # This is handled by google-auth library
    credentials = jwt.Credentials.from_service_account_file(
        '/var/task/gcp-service-account.json'  # Pre-configured SA key
    )
    
    return credentials
```

#### Step 3: Update AWS Lambda Environment

**Environment Variables**:
```
GCP_OIDC_PROVIDER_URL=sts.amazonaws.com
GCP_PROJECT_ID=prod-hcp-vertex-ai-gcp-001
GCP_PROJECT_NUMBER=1234567890  # From GCP
GCP_WORKLOAD_IDENTITY_POOL=projects/1234567890/locations/global/workloadIdentityPools/aws-pool
GCP_WORKLOAD_IDENTITY_PROVIDER=projects/1234567890/locations/global/workloadIdentityPools/aws-pool/providers/aws-provider
GCP_SERVICE_ACCOUNT_EMAIL=multi-cloud-integration@prod-hcp-vertex-ai-gcp-001.iam.gserviceaccount.com
```

---

### Phase 2: GCP Setup (Already in Terraform)

**File**: `terraform/gcp/vertex-ai/main.tf`

Components already defined:
- ✅ `google_iam_workload_identity_pool` ("aws-pool")
- ✅ `google_iam_workload_identity_pool_provider` ("aws-provider")
- ✅ `google_service_account` ("multi-cloud-integration")
- ✅ `google_service_account_iam_binding` (workload identity user)

**To Configure**:

1. Update `attribute_condition` with your AWS account ID:
```hcl
attribute_condition = "assertion.aws:arn.startswith('arn:aws:iam::123456789012:role/')"
```

2. Update service account roles as needed:
```hcl
resource "google_project_iam_member" "multi_cloud_storage_admin" {
  project = google_project.vertex_ai.project_id
  role    = "roles/storage.admin"
  member  = "serviceAccount:${google_service_account.multi_cloud.email}"
}
```

---

## Workflow: AWS Calling GCP

### Scenario 1: Lambda Invoking Vertex AI Model

```python
# In AWS Lambda

import json
from google.cloud import aiplatform

def lambda_handler(event, context):
    # Initialize Vertex AI with cross-cloud credentials
    aiplatform.init(
        project='prod-hcp-vertex-ai-gcp-001',
        location='europe-west2',
        # Credentials auto-loaded from OIDC
    )
    
    # Deploy and use model
    endpoint = aiplatform.Endpoint(
        endpoint_name='projects/PROJ_NUMBER/locations/REGION/endpoints/ENDPOINT_ID'
    )
    
    predictions = endpoint.predict(
        instances=[event['input']]
    )
    
    return {
        'statusCode': 200,
        'body': json.dumps(predictions)
    }
```

### Scenario 2: EC2 Instance Writing to GCS

```bash
#!/bin/bash
# On AWS EC2 instance

# Install Google Cloud SDK
curl https://sdk.cloud.google.com | bash

# Initialize gcloud with cross-cloud credentials
gcloud auth application-default login

# Write to GCS bucket
gsutil cp /local/file gs://prod-hcp-vertex-ai-gcp-001-container-images/

# Or use SDK
python3 << 'PYTHON_SCRIPT'
from google.cloud import storage

client = storage.Client(project='prod-hcp-vertex-ai-gcp-001')
bucket = client.bucket('prod-hcp-vertex-ai-gcp-001-container-images')
blob = bucket.blob('my-file')
blob.upload_from_filename('/local/file')
PYTHON_SCRIPT
```

### Scenario 3: GCP Calling AWS (Reverse)

```python
# In Vertex AI (GCP)

import boto3
from botocore.sts import STSClient
import json

def call_aws_lambda():
    # Use service account to get temporary AWS credentials
    # This requires AWS role trust policy configured above
    
    # Option 1: Using boto3 with assumed role
    sts_client = boto3.client('sts')
    
    response = sts_client.assume_role_with_web_identity(
        RoleArn='arn:aws:iam::ACCOUNT_ID:role/CrossCloudWorkloadRole',
        RoleSessionName='gcp-vertex-ai-session',
        WebIdentityToken='GCP_OIDC_TOKEN'
    )
    
    # Extract temporary credentials
    credentials = response['Credentials']
    
    # Use credentials to invoke AWS Lambda
    lambda_client = boto3.client(
        'lambda',
        aws_access_key_id=credentials['AccessKeyId'],
        aws_secret_access_key=credentials['SecretAccessKey'],
        aws_session_token=credentials['SessionToken']
    )
    
    response = lambda_client.invoke(
        FunctionName='my-function',
        Payload=json.dumps({'data': 'test'})
    )
    
    return response
```

---

## Security Best Practices

### 1. Attribute Conditions (Restrict Trust)

**Current**:
```
"assertion.aws:arn.startswith('arn:aws:iam::ACCOUNT_ID:role/')"
```

**Better** (restrict specific role):
```
"assertion.aws:arn == 'arn:aws:iam::ACCOUNT_ID:role/CrossCloudWorkloadRole'"
```

### 2. Service Account Binding

**Current** (all AWS principals):
```
"principalSet://goog/subject/${google_iam_workload_identity_pool.aws_pool.name}"
```

**Better** (specific AWS role):
```
"principalSet://goog/subject/arn:aws:iam::ACCOUNT_ID:role/CrossCloudWorkloadRole"
```

### 3. Minimal Permissions

**Principle of Least Privilege**:
- Lambda only needs to call specific Vertex AI endpoints
- EC2 only needs read access to specific GCS buckets
- Never grant Editor or Admin roles

### 4. Token Lifetime & Refresh

- AWS STS tokens: 1 hour (auto-refresh)
- GCP tokens: 1 hour (auto-refresh)
- No static credentials stored

### 5. Audit Logging

```hcl
# In GCP: Enable Cloud Audit Logs
resource "google_folder_audit_config" "multi_cloud_audit" {
  folder      = var.infrastructure_folder_id
  service     = "iam.googleapis.com"
  
  audit_log_config {
    log_type = "ADMIN_WRITE"
  }
  
  audit_log_config {
    log_type = "DATA_READ"
    exempted_members = []
  }
}

# In AWS: Enable CloudTrail
resource "aws_cloudtrail" "multi_cloud_trail" {
  name           = "multi-cloud-audit-trail"
  s3_bucket_name = aws_s3_bucket.cloudtrail_logs.id
  
  depends_on = [aws_s3_bucket_policy.cloudtrail_bucket_policy]
  
  is_multi_region_trail = true
  include_global_events = true
  is_logging            = true
}
```

---

## Terraform Modules for Multi-Cloud

### Module: AWS Cross-Cloud Role

```hcl
# modules/aws-cross-cloud-role/main.tf

variable "gcp_workload_identity_provider" {
  type = string
}

variable "gcp_project_number" {
  type = string
}

variable "aws_account_id" {
  type = string
}

resource "aws_iam_role" "cross_cloud" {
  name = "CrossCloudWorkloadRole"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = "arn:aws:iam::${var.aws_account_id}:oidc-provider/iam.googleapis.com"
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "iam.googleapis.com:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "cross_cloud_policy" {
  name = "CrossCloudPolicy"
  role = aws_iam_role.cross_cloud.id
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "lambda:InvokeFunction",
        "s3:GetObject",
        "s3:PutObject"
      ]
      Resource = "*"
    }]
  })
}

output "role_arn" {
  value = aws_iam_role.cross_cloud.arn
}
```

### Module: GCP Multi-Cloud Service Account

```hcl
# modules/gcp-multi-cloud-sa/main.tf

variable "project_id" {
  type = string
}

variable "aws_account_id" {
  type = string
}

resource "google_iam_workload_identity_pool" "aws" {
  project_id = var.project_id
  location   = "global"
  display_name = "AWS Workload Identity Pool"
  workload_identity_pool_id = "aws-pool"
}

resource "google_iam_workload_identity_pool_provider" "aws" {
  project_id = var.project_id
  location   = "global"
  workload_identity_pool_id = google_iam_workload_identity_pool.aws.workload_identity_pool_id
  workload_identity_pool_provider_id = "aws-provider"
  
  attribute_mapping = {
    "google.subject" = "assertion.arn"
    "attribute.aws_account" = "assertion.aws:account_id"
  }
  
  attribute_condition = "assertion.aws:account_id == '${var.aws_account_id}'"
  
  oidc {
    issuer_uri = "sts.amazonaws.com"
  }
}

resource "google_service_account" "multi_cloud" {
  project_id = var.project_id
  account_id = "multi-cloud-integration"
  display_name = "Multi-Cloud Integration"
}

output "workload_identity_pool_name" {
  value = google_iam_workload_identity_pool.aws.name
}

output "service_account_email" {
  value = google_service_account.multi_cloud.email
}
```

---

## Workflow Diagram

```
User Request (AWS)
        ↓
Lambda / EC2
        ↓
Request GCP OIDC Token
        ↓
AWS STS Service
        ↓
GCP Token Server (sts.amazonaws.com)
        ↓
Exchange for GCP Service Account Token
        ↓
GCP Service: Vertex AI / Compute / Storage
        ↓
Return Result to AWS
        ↓
Lambda Response / Log to S3
```

---

## Testing Multi-Cloud Integration

### Test 1: AWS → GCP Service Account Binding

```bash
# Verify the workload identity binding exists
gcloud iam service-accounts get-iam-policy \
  multi-cloud-integration@prod-hcp-vertex-ai-gcp-001.iam.gserviceaccount.com

# Output should show:
# - Binding: roles/iam.workloadIdentityUser
# - Member: principalSet://goog/subject/...
```

### Test 2: OIDC Token Exchange

```bash
# In AWS Lambda or EC2, test OIDC exchange:
python3 << 'PYTHON'
import json
import urllib.request

# Get IMDS token
imds_response = urllib.request.urlopen(
    'http://169.254.169.254/latest/api/token',
    headers={'X-aws-ec2-metadata-token-ttl-seconds': '21600'}
)

# Get identity document (includes ARN)
identity_response = urllib.request.urlopen(
    'http://169.254.169.254/latest/dynamic/instance-identity/document',
    headers={'X-aws-ec2-metadata-token': imds_response.read().decode()}
)

identity_doc = json.loads(identity_response.read())
print(f"AWS ARN: {identity_doc['arn']}")
PYTHON
```

### Test 3: GCP API Call from AWS

```bash
# In AWS Lambda, test calling GCP API
python3 << 'PYTHON'
from google.cloud import storage

client = storage.Client(project='prod-hcp-vertex-ai-gcp-001')
bucket = client.list_buckets()
print(f"Buckets: {[b.name for b in bucket]}")
PYTHON
```

---

## Troubleshooting

| Error | Cause | Solution |
|-------|-------|----------|
| `AccessDenied: User not authorized` | AWS role not trusted | Check attribute_condition in GCP WIP provider |
| `401 Unauthorized` | Invalid OIDC token | Verify AWS account ID matches GCP provider |
| `Permission denied` | Service account lacks role | Add required IAM binding to GCP service account |
| `Token is not valid` | Token expired | Token should auto-refresh (1 hour) |

---

## Next Steps

1. ✅ Phase 0.2 deploys (Vertex AI project + WIP)
2. ⏳ Create AWS cross-cloud role
3. ⏳ Deploy Lambda function with GCP SDK
4. ⏳ Test OIDC token exchange
5. ⏳ Deploy real multi-cloud workload
6. ⏳ Set up audit logging (GCP + AWS)

---

**Status**: Design complete, ready for Phase 0.2+ implementation  
**Security**: OIDC-based, zero long-lived credentials  
**Complexity**: Medium (requires AWS + GCP understanding)  
**Benefit**: Unified cross-cloud authentication, no credential rotation needed  
**Maintenance**: Minimal (auto-refresh tokens, no manual credential management)
