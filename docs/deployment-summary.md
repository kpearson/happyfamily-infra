# Token Usage Tracking - Complete Implementation Summary

## Overview

This document summarizes the complete implementation of token usage tracking with Cognito integration across all three codebases. The system tracks AI model token usage per authenticated user, enabling subscription-based limits and detailed analytics.

## Architecture Summary

```mermaid
graph TB
    subgraph "Frontend"
        A[User] --> B[WebUI Frontend]
    end
    
    subgraph "Authentication"
        C[Cognito User Pool] --> D[JWT Tokens]
        D --> E[User Context]
    end
    
    subgraph "Backend Services"
        F[WebUI Backend] --> G[Bedrock Gateway]
        G --> H[AI Models]
    end
    
    subgraph "Usage Tracking"
        I[CloudWatch Logs] --> J[Lambda Processor]
        J --> K[TimeStream Database]
        J --> L[Redis Cache]
    end
    
    subgraph "Infrastructure"
        M[VPC] --> N[Security Groups]
        N --> O[ECS Cluster]
        P[Parameter Store] --> Q[Service Discovery]
    end
    
    B --> C
    E --> F
    F --> G
    G --> I
    
    style C fill:#e1f5fe
    style K fill:#f3e5f5
    style L fill:#fff3e0
```

## Implementation Status

### ✅ Completed Components

#### 1. Infrastructure (happyfamily-infra)
- **Existing Infrastructure Documentation**: Complete Cognito integration documented
- **Usage Tracking Infrastructure**: CloudFormation template with Cognito integration
- **Parameter Files**: Dev and prod configurations with Cognito references
- **Cost Optimization**: Free tier configuration, $20 budgets, usage quotas
- **Multi-Service Architecture**: Deployment scripts and blue/green strategy

#### 2. Current Codebase Analysis
- **Lambda Processor**: Existing code with JWT extraction and user ID resolution
- **Token Counter**: Tiktoken-based counting with comprehensive logging
- **WebUI Authentication**: Complete Cognito OAuth integration
- **Bedrock Gateway**: Bearer token authentication with CloudWatch logging

### 🔄 Integration Requirements

The following changes are needed across the three codebases to complete the Cognito integration:

#### 1. WebUI Backend (happyfamily-webui)
**Files to Modify:**
- `backend/open_webui/utils/auth.py`: Enhanced logging with user context
- `backend/open_webui/main.py`: Middleware for user context headers
- `backend/open_webui/config.py`: Additional environment variables

**Key Changes:**
- Add user context to CloudWatch logs
- Include subscription tier in JWT tokens
- Pass user headers to downstream services

#### 2. Bedrock Gateway (happyfamily-bedrock-gateway-container)
**Files to Modify:**
- `src/api/auth.py`: User context extraction from headers/JWT
- `src/api/models/token_counter.py`: Enhanced logging with user data
- `src/api/main.py`: Usage limit enforcement

**Key Changes:**
- Extract user context from requests
- Implement subscription-based usage limits
- Enhanced token usage logging

#### 3. Lambda Processor (happyfamily-platform)
**Files to Modify:**
- `src/usage_processor/lambda_function.py`: Cognito user data enrichment

**Key Changes:**
- Add Cognito client for user data lookup
- Enhanced usage record creation
- Redis usage counter updates

## Deployment Plan

### Phase 1: Infrastructure Deployment ⏳
```bash
# Deploy usage tracking infrastructure
./scripts/deploy-service.sh usage-tracking dev deploy

# Verify Parameter Store configuration
aws ssm get-parameters-by-path --path "/happyfamily/dev/usage-tracking/" --profile happyfamily
```

### Phase 2: Application Integration 🔄
1. **WebUI Backend Updates**: Add user context logging and headers
2. **Bedrock Gateway Updates**: User context extraction and usage limits
3. **Lambda Function Updates**: Cognito integration and enhanced processing

### Phase 3: Testing & Validation 🔄
1. **End-to-End Testing**: User login → token usage → tracking verification
2. **Usage Limit Testing**: Subscription tier enforcement
3. **Dashboard Validation**: Per-user metrics and cost allocation

## Current User Data Structure

### Cognito User Attributes
```json
{
  "sub": "98715300-4041-705b-0d07-f006e68dd6ad",
  "email": "user@example.com",
  "name": "User Name",
  "custom:subscription_tier": "pro",
  "custom:subscription_status": "active",
  "custom:trial_end_date": "2025-03-30",
  "custom:stripe_customer_id": "cus_xyz123"
}
```

### Enhanced JWT Token (Proposed)
```json
{
  "sub": "98715300-4041-705b-0d07-f006e68dd6ad",
  "email": "user@example.com",
  "name": "User Name",
  "subscription_tier": "pro",
  "subscription_status": "active",
  "trial_end_date": "2025-03-30",
  "iat": 1640995200,
  "exp": 1641081600
}
```

### Token Usage Record (Enhanced)
```json
{
  "user_id": "98715300-4041-705b-0d07-f006e68dd6ad",
  "subscription_tier": "pro",
  "subscription_status": "active",
  "input_tokens": 150,
  "output_tokens": 300,
  "total_tokens": 450,
  "model_name": "anthropic.claude-3-sonnet",
  "request_id": "req_abc123",
  "timestamp": "2025-06-28T22:30:00Z"
}
```

## Key Features Enabled

### 1. User-Centric Analytics
- **Per-User Usage**: Track tokens by individual user
- **Subscription Analytics**: Usage patterns by tier (free/pro)
- **Cost Allocation**: Accurate per-user cost tracking

### 2. Usage Enforcement
- **Tier-Based Limits**: Different limits for free/pro users
- **Real-Time Enforcement**: Redis-based usage counters
- **Graceful Degradation**: Soft limits with notifications

### 3. Business Intelligence
- **Churn Prediction**: Low usage patterns indicate risk
- **Tier Optimization**: Data-driven tier pricing
- **Feature Usage**: Which AI features are most popular

### 4. Cost Management
- **Per-User Costs**: Accurate cost attribution
- **Budget Alerts**: $20 total budget with per-user breakdown
- **Usage Forecasting**: Predict monthly costs by user behavior

## Environment Configuration

### Parameter Store Paths (Post-Deployment)
```
/happyfamily/dev/usage-tracking/redis/endpoint
/happyfamily/dev/usage-tracking/redis/port
/happyfamily/dev/usage-tracking/timestream/database
/happyfamily/dev/usage-tracking/timestream/table
/happyfamily/dev/usage-tracking/cognito/user-pool-id
/happyfamily/dev/usage-tracking/quotas/timestream-writes-per-hour
```

### Required Environment Variables
**WebUI Backend:**
- `COGNITO_USER_POOL_ID`: For user data enrichment
- `REDIS_ENDPOINT`: For usage limit checking
- `USAGE_TRACKING_ENABLED`: Feature flag

**Bedrock Gateway:**
- `COGNITO_USER_POOL_ID`: For JWT validation
- `REDIS_ENDPOINT`: For usage counters
- `USAGE_LIMITS_ENABLED`: Feature flag

**Lambda Processor:**
- `COGNITO_USER_POOL_ID`: For user data enrichment
- `REDIS_ENDPOINT`: For counter updates
- `TIMESTREAM_DATABASE`: Target database

## Monitoring & Dashboards

### CloudWatch Dashboards
1. **Usage Overview**: Total tokens, requests per hour
2. **Per-User Metrics**: Top users, usage by tier
3. **Cost Tracking**: Spend by user, tier, model
4. **System Health**: Lambda errors, Redis performance

### Key Metrics
- **Token Usage Rate**: Tokens per hour by tier
- **User Activity**: Active users per day
- **Cost Per User**: Average cost by subscription tier
- **Error Rates**: Failed requests, processing errors

## Security Considerations

### Data Privacy
- **User Data**: Only store necessary usage metrics
- **JWT Tokens**: Short-lived (1 hour) with refresh capability
- **Log Retention**: CloudWatch logs retained per compliance needs

### Access Control
- **Parameter Store**: Scoped access per service
- **Cognito Integration**: Read-only access for enrichment
- **Redis Access**: Private network only

## Cost Optimization

### Current Configuration
- **Redis**: Single t3.micro node (~$11/month)
- **TimeStream**: Free tier eligible (1GB writes/month)
- **Lambda**: Pay-per-execution model
- **Parameter Store**: Standard parameters (free)

### Scaling Path
1. **Growth**: Monitor usage patterns
2. **Upgrade Triggers**: Memory/CPU thresholds
3. **Cost Alerts**: $20 budget with 80% warnings

## Next Steps

### Immediate (This Week)
1. **Deploy Infrastructure**: Complete usage tracking deployment
2. **Verify Integration**: Test Parameter Store connectivity
3. **Plan Application Changes**: Detailed code changes for each repo

### Short Term (Next 2 Weeks)
1. **Implement Backend Changes**: WebUI and Gateway updates
2. **Deploy Lambda Updates**: Enhanced Cognito integration
3. **End-to-End Testing**: Complete user flow validation

### Medium Term (Next Month)
1. **Advanced Analytics**: Custom dashboards and reports
2. **Usage Optimization**: Fine-tune limits and costs
3. **Feature Enhancements**: Additional tracking metrics

This implementation provides a robust foundation for token usage tracking with comprehensive user integration, cost management, and scalability for future growth.