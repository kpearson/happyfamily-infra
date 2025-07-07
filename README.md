# HappyFamily Infrastructure - Simplified Usage Limits

## Overview

This repository contains the simplified infrastructure for implementing per-user Bedrock usage limits using Redis counters and backend integration.

**Layered Architecture**

  shared-infrastructure.yaml      # VPC, ECS cluster, load balancers
  shared-data-infrastructure.yaml # Redis, RDS, data services
  webui-service.yaml              # WebUI task def, SG, IAM, SSM params
  bedrock-gateway-service.yaml    # Bedrock task def, SG, IAM, SSM params

## Architecture

The simplified approach eliminates complex TimeStream tracking in favor of:

- **Redis-based usage counters** for real-time limit enforcement
- **Backend service integration** with existing Cognito authentication
- **Eventual consistency** with user-friendly soft limits
- **Zero additional infrastructure** beyond existing Redis

## Documentation

- **[Simplified Planning Doc](docs/simplified-cognito-bedrock-limits.md)** - Complete architecture and implementation guide
- **[Multi-Service Architecture](docs/multi-service-architecture.md)** - Project structure for extensibility
- **[Deployment Guide](docs/deployment-guide.md)** - CloudFormation deployment instructions

## Quick Start

1. **Deploy Redis Infrastructure**:

   ```bash
   aws cloudformation deploy \
     --template-file cloudformation/shared-data-infrastructure.yaml \
     --stack-name happyfamily-redis-prod \
     --parameter-overrides file://shared-resources/parameters/shared-data-prod-parameters.json \
     --capabilities CAPABILITY_NAMED_IAM
   ```

2. **Integrate with Backend**: Add Redis usage tracking to existing Bedrock calls (see simplified planning doc)

3. **Configure Usage Tiers**: Update Parameter Store with tier limits

## Repository Structure

```
happyfamily-infra/
├── cloudformation/                    # CloudFormation templates
│   └── shared-data-infrastructure.yaml  # Redis infrastructure
├── scripts/                          # Deployment and management scripts
├── shared-resources/                 # Shared configuration and parameters
│   ├── parameters/
│   └── cloudformation-parameters/
├── existing-infrastructure/          # Documentation of current AWS state
├── docs/                            # Architecture documentation
│   ├── simplified-cognito-bedrock-limits.md
│   ├── multi-service-architecture.md
│   └── deployment-guide.md
└── tests/                           # Infrastructure validation
```

## Key Features

- **Zero Infrastructure Cost**: Uses existing Redis instance
- **1-Week Implementation**: Minimal backend changes required
- **User-Friendly Limits**: Soft enforcement with graceful overages
- **Real-Time Tracking**: Immediate limit checking with async updates
- **Extensible Framework**: Ready for additional services

## Infrastructure Components

### Current: Redis Usage Tracking

- **Redis ElastiCache**: Per-user usage counters with auto-expiration
- **VPC Integration**: Deployed in existing private subnets
- **Parameter Store**: Service discovery and configuration
- **IAM Roles**: ECS task permissions for Redis access

### Integration Strategy

- **Minimal Integration**: References existing infrastructure without importing
- **Low Risk**: No disruption to existing services
- **Backend-Only**: All logic in existing ECS services

## Cost

- **Redis**: $0 (existing infrastructure)
- **Additional Services**: $0 (none required)
- **Total Monthly Cost**: ~$5-10 for Redis only

## Benefits vs Complex Approach

- ✅ **90% less complexity** - No TimeStream, Lambda processors, or cross-service coordination
- ✅ **Faster development** - 1 week vs months of implementation
- ✅ **Better user experience** - Soft limits with upgrade prompts
- ✅ **Lower costs** - No additional AWS services
- ✅ **Easier maintenance** - Single point of implementation

## Environment Configuration

### Development

- Redis: Single node, `cache.t3.micro`
- Cost: ~$5/month
- Usage limits: Conservative defaults

### Production  

- Redis: Single node, `cache.t3.micro` (free tier eligible)
- Cost: ~$10/month
- Usage limits: Tiered (free/premium/enterprise)

## Integration with Existing Services

The infrastructure integrates with existing ECS services:

- **Backend Service**: Redis usage tracking integration
- **Cognito**: User authentication and tier management
- **Parameter Store**: Configuration and service discovery

### Backend Integration Steps

1. Add Redis client to existing backend
2. Implement usage tracking in Bedrock call handler
3. Configure tier limits from Parameter Store
4. Add upgrade prompts to UI

## Team Collaboration

Multiple teams across different codebases can use this infrastructure:

- Simple Redis key structure for usage tracking
- Service-specific configuration via Parameter Store
- Shared monitoring with per-service metrics
- Minimal coordination required

## Support

For deployment issues or infrastructure questions, see:

- CloudFormation stack events in AWS Console
- CloudWatch logs for Redis performance
- Infrastructure survey data in `existing-infrastructure/raw-data/`
