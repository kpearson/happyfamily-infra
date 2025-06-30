# HappyFamily Infrastructure

AWS infrastructure as code for the HappyFamily services ecosystem.

## Overview

This repository manages AWS infrastructure using CloudFormation, with a focus on token usage tracking infrastructure that integrates with existing services. The infrastructure is designed to support multiple services and teams collaborating across different codebases.

## Quick Start

### Deploy Token Usage Tracking Infrastructure

```bash
# Deploy to development environment
./scripts/deploy-usage-tracking.sh --environment dev

# Deploy to production environment
./scripts/deploy-usage-tracking.sh --environment prod
```

### Prerequisites

- AWS CLI configured with `happyfamily` profile
- CloudFormation deployment permissions
- Access to existing VPC: `vpc-00117ef53e7493b75`

## Repository Structure

```
happyfamily-infra/
├── cloudformation/                    # CloudFormation templates
│   └── usage-tracking-infrastructure.yaml
├── scripts/                          # Deployment and management scripts
│   ├── deploy-usage-tracking.sh
│   └── delete-usage-tracking.sh
├── shared-resources/                 # Shared configuration and parameters
│   ├── parameters/
│   └── cloudformation-parameters/
├── existing-infrastructure/          # Documentation of current AWS state
└── docs/                            # Additional documentation
```

## Infrastructure Components

### Current: Token Usage Tracking
- **TimeStream Database**: Time-series analytics for token usage
- **Redis ElastiCache**: Real-time usage limit checking
- **VPC Integration**: Deployed in existing `webui-vpc`
- **Multi-AZ**: Production deployments across us-west-2a and us-west-2b

### Integration Strategy
- **Minimal Integration**: References existing infrastructure without importing
- **Low Risk**: No disruption to existing services
- **Future Ready**: Structured for migration to comprehensive management

## Key Features

- ✅ Multi-service collaboration support
- ✅ Environment separation (dev/prod)
- ✅ Cost optimization with right-sized instances
- ✅ Comprehensive monitoring and alerting
- ✅ Security best practices with private networking
- ✅ Service discovery integration

## Documentation

- **[Token Tracking README](TOKEN_TRACKING_README.md)**: Complete design documentation
- **[Integration Requirements](existing-infrastructure/docs/integration-requirements.md)**: Analysis of existing infrastructure
- **[Migration Guide](docs/migration-to-comprehensive-management.md)**: Future comprehensive management strategy

## Environment Configuration

### Development
- TimeStream: 30-day retention, single Redis node
- Cost: ~$10-20/month
- Instance: `cache.t3.micro`

### Production  
- TimeStream: 90-day retention, Multi-AZ Redis cluster
- Cost: ~$70-250/month
- Instance: `cache.t3.small` or `cache.r6g.large`

## Integration with Existing Services

The infrastructure integrates with existing ECS services:

- **OpenWebUI Service**: Container access to Redis and TimeStream
- **Bedrock Gateway Service**: Usage tracking and limit enforcement
- **Future Services**: Designed for easy onboarding of new services

### Service Onboarding
1. Add service security group to Redis access rules
2. Grant TimeStream IAM permissions
3. Configure service discovery for Redis endpoint
4. Update monitoring dashboards

## Team Collaboration

Multiple teams across different codebases use this infrastructure:
- Namespace isolation via Redis key prefixes
- Service-specific IAM roles and permissions
- Shared monitoring with per-service metrics
- Change management with infrastructure versioning

## Support

For deployment issues or infrastructure questions, see:
- CloudFormation stack events in AWS Console
- CloudWatch logs for deployment scripts
- Infrastructure survey data in `existing-infrastructure/raw-data/`