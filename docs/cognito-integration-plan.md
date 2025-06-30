# Cognito Integration Plan for Token Usage Tracking

## Overview

This document outlines the design changes needed across all three codebases to fully integrate Cognito authentication with the token usage tracking system. The goal is to link token usage to authenticated users while maintaining the existing authentication flows.

## Current Architecture

### Codebase Structure
```
happyfamily-infra/                    # Infrastructure as Code
├── cloudformation/
│   ├── usage-tracking-infrastructure.yaml
│   └── existing-infrastructure.yaml  # Now includes Cognito
├── scripts/
└── docs/

happyfamily-webui/                    # Frontend & Backend Monolith
├── backend/open_webui/
│   ├── config.py                     # Cognito OAuth integration
│   ├── utils/auth.py                 # JWT processing
│   └── main.py                       # FastAPI app
└── frontend/                         # Svelte frontend

happyfamily-bedrock-gateway-container/ # AI Gateway Service
├── src/api/
│   ├── auth.py                       # API key authentication
│   ├── models/token_counter.py       # Token counting logic
│   └── main.py                       # FastAPI service
└── Dockerfile

happyfamily-platform/                 # Lambda Functions
├── src/usage_processor/
│   └── lambda_function.py            # TimeStream/Redis writer
└── deployment/
```

### Current Authentication Flow
```mermaid
graph TB
    A[User] --> B[WebUI Frontend]
    B --> C[Cognito OAuth Login]
    C --> D[WebUI Backend]
    D --> E[JWT Token Creation]
    E --> F[API Requests to Bedrock Gateway]
    F --> G[Bearer Token Auth]
    G --> H[AI Model Requests]
    H --> I[CloudWatch Logs]
    I --> J[Lambda Processor]
    J --> K[TimeStream + Redis]
```

## Integration Changes Required

### 1. Infrastructure (happyfamily-infra)

#### Current State ✅
- Cognito User Pools documented in existing-infrastructure.yaml
- Usage tracking infrastructure deployed
- Parameter Store configuration for service discovery

#### Required Changes
1. **Update Parameter Files**: Add Cognito references to usage tracking parameters
2. **IAM Policies**: Add Cognito User Pool access to Lambda and ECS roles
3. **Environment Variables**: Define Cognito integration parameters

#### Implementation

**A. Update Parameter Files**

`shared-resources/parameters/usage-tracking-dev-parameters.json`:
```json
[
  {
    "ParameterKey": "CognitoUserPoolId",
    "ParameterValue": "us-west-2_YNC88iNLt"
  },
  {
    "ParameterKey": "CognitoUserPoolArn", 
    "ParameterValue": "arn:aws:cognito-idp:us-west-2:209479305950:userpool/us-west-2_YNC88iNLt"
  }
]
```

**B. Update Usage Tracking Template**

Add Cognito parameters and IAM policies:
```yaml
Parameters:
  CognitoUserPoolId:
    Type: String
    Description: Cognito User Pool ID for user identification

  CognitoUserPoolArn:
    Type: String
    Description: Cognito User Pool ARN for IAM policies

Resources:
  # Enhanced Lambda Role with Cognito access
  LambdaExecutionRole:
    Properties:
      Policies:
        - PolicyName: CognitoReadAccess
          PolicyDocument:
            Statement:
              - Effect: Allow
                Action:
                  - cognito-idp:AdminGetUser
                  - cognito-idp:ListUsers
                Resource: !Ref CognitoUserPoolArn

  # Parameter Store for Cognito integration
  CognitoUserPoolParameter:
    Type: AWS::SSM::Parameter
    Properties:
      Name: !Sub '/happyfamily/${Environment}/usage-tracking/cognito/user-pool-id'
      Value: !Ref CognitoUserPoolId
```

### 2. WebUI Backend (happyfamily-webui)

#### Current State ✅
- Complete Cognito OAuth integration
- JWT token creation and validation
- User session management

#### Required Changes
1. **Token Usage Logging**: Add user context to CloudWatch logs
2. **API Integration**: Pass user context to Bedrock Gateway
3. **User Data Enhancement**: Include subscription tier in requests

#### Implementation

**A. Enhanced Logging (`backend/open_webui/utils/auth.py`)**
```python
import logging
import json
from typing import Optional

# Configure CloudWatch-compatible logging
usage_logger = logging.getLogger("token_usage")
usage_logger.setLevel(logging.INFO)

def log_user_context(user_data: dict, request_context: dict):
    """Log user context for token usage tracking"""
    log_entry = {
        "event_type": "user_request_start",
        "user_id": user_data.get("sub"),
        "email": user_data.get("email"),
        "subscription_tier": user_data.get("custom:subscription_tier", "free"),
        "subscription_status": user_data.get("custom:subscription_status", "trial"),
        "trial_end_date": user_data.get("custom:trial_end_date"),
        "request_id": request_context.get("request_id"),
        "timestamp": request_context.get("timestamp"),
        "endpoint": request_context.get("endpoint")
    }
    
    usage_logger.info(json.dumps(log_entry))

def create_enhanced_jwt_token(user_data: dict) -> str:
    """Create JWT token with enhanced user context for usage tracking"""
    token_payload = {
        "sub": user_data["sub"],
        "email": user_data.get("email"),
        "name": user_data.get("name"),
        # Add subscription context for usage tracking
        "subscription_tier": user_data.get("custom:subscription_tier", "free"),
        "subscription_status": user_data.get("custom:subscription_status", "trial"),
        "trial_end_date": user_data.get("custom:trial_end_date"),
        "iat": datetime.utcnow(),
        "exp": datetime.utcnow() + timedelta(hours=1)
    }
    
    return jwt.encode(token_payload, JWT_SECRET, algorithm="HS256")
```

**B. API Request Enhancement (`backend/open_webui/main.py`)**
```python
from fastapi import Request, Depends
from .utils.auth import get_current_user, log_user_context

@app.middleware("http")
async def add_user_context_logging(request: Request, call_next):
    """Add user context to all API requests for usage tracking"""
    
    # Extract user from JWT token
    user = await get_current_user(request)
    
    if user and request.url.path.startswith("/api/"):
        # Log user context for usage tracking
        request_context = {
            "request_id": str(uuid.uuid4()),
            "timestamp": datetime.utcnow().isoformat(),
            "endpoint": request.url.path,
            "method": request.method
        }
        
        log_user_context(user, request_context)
        
        # Add user context to request headers for downstream services
        request.headers["X-User-ID"] = user["sub"]
        request.headers["X-User-Tier"] = user.get("subscription_tier", "free")
        request.headers["X-Request-ID"] = request_context["request_id"]
    
    response = await call_next(request)
    return response
```

### 3. Bedrock Gateway (happyfamily-bedrock-gateway-container)

#### Current State ✅
- Bearer token authentication
- Token counting with tiktoken
- CloudWatch logging

#### Required Changes
1. **User Context Extraction**: Extract user info from headers
2. **Enhanced Logging**: Include user context in token usage logs
3. **Usage Limits**: Implement per-user token limits based on subscription tier

#### Implementation

**A. Enhanced Authentication (`src/api/auth.py`)**
```python
from fastapi import Request, HTTPException, Header
from typing import Optional
import jwt
import logging

logger = logging.getLogger(__name__)

class UserContext:
    def __init__(self, user_id: str, tier: str, request_id: str):
        self.user_id = user_id
        self.subscription_tier = tier
        self.request_id = request_id

async def get_user_context(
    request: Request,
    x_user_id: Optional[str] = Header(None),
    x_user_tier: Optional[str] = Header(None),
    x_request_id: Optional[str] = Header(None)
) -> Optional[UserContext]:
    """Extract user context from request headers or JWT token"""
    
    # Try to get from headers first (from WebUI)
    if x_user_id and x_user_tier:
        return UserContext(x_user_id, x_user_tier, x_request_id or "unknown")
    
    # Fallback: extract from Authorization header JWT
    auth_header = request.headers.get("Authorization")
    if auth_header and auth_header.startswith("Bearer "):
        token = auth_header[7:]
        try:
            # Decode JWT without verification (since it's from internal service)
            payload = jwt.decode(token, options={"verify_signature": False})
            user_id = payload.get("sub") or payload.get("cognito:username")
            tier = payload.get("subscription_tier", "free")
            
            return UserContext(user_id, tier, x_request_id or "unknown")
        except Exception as e:
            logger.warning(f"Failed to decode JWT token: {e}")
    
    return None

# Usage limits by subscription tier
USAGE_LIMITS = {
    "free": {"daily_tokens": 10000, "concurrent_requests": 2},
    "pro": {"daily_tokens": 100000, "concurrent_requests": 10},
    "enterprise": {"daily_tokens": 1000000, "concurrent_requests": 50}
}

async def check_usage_limits(user_context: UserContext) -> bool:
    """Check if user is within usage limits for their tier"""
    if not user_context:
        return True  # Allow unauthenticated requests for backward compatibility
    
    limits = USAGE_LIMITS.get(user_context.subscription_tier, USAGE_LIMITS["free"])
    
    # TODO: Implement Redis-based usage checking
    # This would query Redis for current daily usage
    # For now, always return True
    return True
```

**B. Enhanced Token Logging (`src/api/models/token_counter.py`)**
```python
import json
import logging
from datetime import datetime
from typing import Optional, Dict, Any

# Configure CloudWatch-compatible logging
usage_logger = logging.getLogger("token_usage")
usage_logger.setLevel(logging.INFO)

class TokenUsageLogger:
    @staticmethod
    def log_token_usage(
        input_tokens: int,
        output_tokens: int,
        model_name: str,
        user_context: Optional[UserContext] = None,
        cache_stats: Optional[Dict[str, int]] = None
    ):
        """Log token usage with user context for Lambda processing"""
        
        log_entry = {
            "event_type": "token_usage",
            "timestamp": datetime.utcnow().isoformat(),
            "model_name": model_name,
            "input_tokens": input_tokens,
            "output_tokens": output_tokens,
            "total_tokens": input_tokens + output_tokens,
            "cache_read_input_tokens": cache_stats.get("cache_read", 0) if cache_stats else 0,
            "cache_write_input_tokens": cache_stats.get("cache_write", 0) if cache_stats else 0,
        }
        
        # Add user context if available
        if user_context:
            log_entry.update({
                "user_id": user_context.user_id,
                "subscription_tier": user_context.subscription_tier,
                "request_id": user_context.request_id
            })
        else:
            # Fallback for backward compatibility
            log_entry.update({
                "user_id": "anonymous",
                "subscription_tier": "unknown",
                "request_id": "unknown"
            })
        
        usage_logger.info(json.dumps(log_entry))

# Enhanced TokenCounter class
class TokenCounter:
    def __init__(self):
        self.logger = TokenUsageLogger()
    
    def count_and_log(
        self,
        input_text: str,
        output_text: str,
        model_name: str,
        user_context: Optional[UserContext] = None,
        cache_stats: Optional[Dict[str, int]] = None
    ) -> Dict[str, int]:
        """Count tokens and log usage with user context"""
        
        input_tokens = self.count_tokens(input_text)
        output_tokens = self.count_tokens(output_text)
        
        # Log the usage
        self.logger.log_token_usage(
            input_tokens=input_tokens,
            output_tokens=output_tokens,
            model_name=model_name,
            user_context=user_context,
            cache_stats=cache_stats
        )
        
        return {
            "input_tokens": input_tokens,
            "output_tokens": output_tokens,
            "total_tokens": input_tokens + output_tokens
        }
```

**C. API Endpoint Integration (`src/api/main.py`)**
```python
from .auth import get_user_context, check_usage_limits, UserContext
from .models.token_counter import TokenCounter

@app.post("/api/chat")
async def chat_endpoint(
    request: ChatRequest,
    user_context: Optional[UserContext] = Depends(get_user_context)
):
    """Enhanced chat endpoint with user context and usage tracking"""
    
    # Check usage limits
    if not await check_usage_limits(user_context):
        raise HTTPException(
            status_code=429,
            detail="Usage limit exceeded for your subscription tier"
        )
    
    # Process the chat request
    response = await process_chat_request(request)
    
    # Count and log tokens with user context
    token_counter = TokenCounter()
    token_stats = token_counter.count_and_log(
        input_text=request.message,
        output_text=response.content,
        model_name=request.model,
        user_context=user_context,
        cache_stats=response.cache_stats  # If available
    )
    
    return {
        "response": response.content,
        "token_usage": token_stats
    }
```

### 4. Lambda Processor (happyfamily-platform)

#### Current State ✅
- CloudWatch log processing
- JWT token extraction and validation
- TimeStream and Redis integration
- User ID resolution from both `sub` and `cognito:username`

#### Required Changes
1. **Enhanced User Data**: Extract subscription tier from logs
2. **Usage Aggregation**: Group usage by subscription tier
3. **Real-time Limits**: Update Redis with per-user usage counters

#### Implementation

**A. Enhanced Log Processing (`src/usage_processor/lambda_function.py`)**
```python
import json
import boto3
from datetime import datetime
from typing import Dict, Any, Optional

# Add Cognito client for user data enrichment
cognito_client = boto3.client('cognito-idp')

def enrich_user_data(user_id: str, user_pool_id: str) -> Dict[str, Any]:
    """Enrich user data from Cognito User Pool"""
    try:
        response = cognito_client.admin_get_user(
            UserPoolId=user_pool_id,
            Username=user_id
        )
        
        # Extract custom attributes
        user_attributes = {}
        for attr in response.get('UserAttributes', []):
            user_attributes[attr['Name']] = attr['Value']
        
        return {
            "subscription_tier": user_attributes.get("custom:subscription_tier", "free"),
            "subscription_status": user_attributes.get("custom:subscription_status", "trial"),
            "trial_end_date": user_attributes.get("custom:trial_end_date"),
            "email": user_attributes.get("email"),
            "name": user_attributes.get("name")
        }
    except Exception as e:
        logger.warning(f"Failed to enrich user data for {user_id}: {e}")
        return {
            "subscription_tier": "unknown",
            "subscription_status": "unknown"
        }

def process_enhanced_log_entry(log_entry: Dict[str, Any]) -> Optional[Dict[str, Any]]:
    """Process log entry with enhanced user context"""
    
    # Extract user context (now available directly in logs)
    user_id = log_entry.get("user_id")
    subscription_tier = log_entry.get("subscription_tier", "unknown")
    
    # If subscription tier is missing, enrich from Cognito
    if subscription_tier == "unknown" and user_id and user_id != "anonymous":
        user_pool_id = os.environ.get('COGNITO_USER_POOL_ID')
        if user_pool_id:
            enriched_data = enrich_user_data(user_id, user_pool_id)
            subscription_tier = enriched_data["subscription_tier"]
    
    # Create enhanced usage record
    usage_record = {
        "user_id": user_id or "anonymous",
        "subscription_tier": subscription_tier,
        "input_tokens": log_entry.get("input_tokens", 0),
        "output_tokens": log_entry.get("output_tokens", 0),
        "total_tokens": log_entry.get("total_tokens", 0),
        "cache_read_input_tokens": log_entry.get("cache_read_input_tokens", 0),
        "cache_write_input_tokens": log_entry.get("cache_write_input_tokens", 0),
        "model_name": log_entry.get("model_name", "unknown"),
        "request_id": log_entry.get("request_id", "unknown"),
        "timestamp": log_entry.get("timestamp", datetime.utcnow().isoformat())
    }
    
    return usage_record

def update_redis_usage_counters(usage_record: Dict[str, Any]):
    """Update Redis with real-time usage counters"""
    try:
        # Daily usage counter per user
        daily_key = f"usage:daily:{usage_record['user_id']}:{datetime.now().strftime('%Y-%m-%d')}"
        redis_client.hincrby(daily_key, "total_tokens", usage_record["total_tokens"])
        redis_client.hincrby(daily_key, "requests", 1)
        redis_client.expire(daily_key, 86400 * 7)  # Keep for 7 days
        
        # Per-tier aggregation
        tier_key = f"usage:tier:{usage_record['subscription_tier']}:{datetime.now().strftime('%Y-%m-%d')}"
        redis_client.hincrby(tier_key, "total_tokens", usage_record["total_tokens"])
        redis_client.hincrby(tier_key, "users", 1)
        redis_client.expire(tier_key, 86400 * 30)  # Keep for 30 days
        
        logger.info(f"Updated Redis counters for user {usage_record['user_id']}")
        
    except Exception as e:
        logger.error(f"Failed to update Redis counters: {e}")
```

## Deployment Plan

### Phase 1: Infrastructure Updates
1. **Update existing-infrastructure.yaml** with Cognito documentation ✅
2. **Update parameter files** with Cognito references
3. **Deploy enhanced IAM policies** for Cognito access
4. **Test infrastructure connectivity**

### Phase 2: Backend Integration
1. **Deploy WebUI backend changes** for enhanced logging
2. **Update Bedrock Gateway** with user context extraction
3. **Test end-to-end authentication flow**

### Phase 3: Lambda Enhancement
1. **Deploy Lambda function updates** for Cognito integration
2. **Test CloudWatch log processing** with user context
3. **Verify TimeStream and Redis data** includes user information

### Phase 4: Monitoring & Validation
1. **Deploy enhanced dashboards** with per-user metrics
2. **Test usage limit enforcement**
3. **Validate cost allocation** by subscription tier

## Benefits of This Integration

### 1. User-Centric Usage Tracking
- Link token usage to specific authenticated users
- Track usage patterns by subscription tier
- Enable per-user usage limits and billing

### 2. Enhanced Security
- All requests tied to authenticated users
- Audit trail for token usage
- Subscription-based access control

### 3. Business Intelligence
- Usage analytics by customer segment
- Subscription tier effectiveness analysis
- Churn prediction based on usage patterns

### 4. Cost Management
- Accurate cost allocation per user
- Usage-based pricing models
- Automatic usage limit enforcement

This integration maintains backward compatibility while adding comprehensive user context to the token usage tracking system, enabling advanced features like per-user limits, detailed analytics, and subscription-based access control.