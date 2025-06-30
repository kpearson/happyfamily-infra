# Multi-Service Deployment Guide

## Overview

This guide explains how to deploy multiple services in the HappyFamily infrastructure using the modular CloudFormation approach.

## Service Architecture

```
┌─────────────────────┐
│   Usage Tracking    │  ← Redis + TimeStream
│   (Independent)     │
└─────────────────────┘
           ↑
┌─────────────────────┐
│   Auth Service      │  ← PostgreSQL + shares Redis
│   (Uses Redis)     │
└─────────────────────┘
           ↑
┌─────────────────────┐
│   API Gateway       │  ← Routes to all services
│   (Orchestrates)    │
└─────────────────────┘
           ↑
┌─────────────────────┐
│   Monitoring        │  ← Dashboards for all services
│   (Observes All)    │
└─────────────────────┘
```

## Service Deployment Order

### 1. Usage Tracking (Independent)
- TimeStream database and table
- Redis cluster (shared with other services)
- Parameter Store configuration
- Basic monitoring

### 2. Auth Service (Depends on Usage Tracking)
- PostgreSQL RDS instance
- Access to shared Redis from Usage Tracking
- Cross-service security group references
- Parameter Store integration

### 3. API Gateway (Depends on Auth + Usage Tracking)
- Routes traffic to backend services
- Authentication integration
- Rate limiting and monitoring

### 4. Monitoring (Depends on All Services)
- Cross-service dashboards
- Aggregated alerting
- Cost monitoring across all services

## Deployment Commands

### Deploy Individual Service

```bash
# Deploy usage tracking to dev
./scripts/deploy-service.sh usage-tracking dev deploy

# Deploy auth service to prod
./scripts/deploy-service.sh auth-service prod deploy
```

### Deploy All Services

```bash
# Deploy everything to dev environment
./scripts/deploy-service.sh all dev deploy

# Deploy everything to prod environment  
./scripts/deploy-service.sh all prod deploy
```

### Check Status

```bash
# Check all services in dev
./scripts/deploy-service.sh all dev status

# Check specific service
./scripts/deploy-service.sh auth-service prod status
```

### Delete Services

```bash
# Delete specific service
./scripts/deploy-service.sh auth-service dev delete

# Delete all services (in reverse dependency order)
./scripts/deploy-service.sh all dev delete
```

## Cross-Service Integration

### Parameter Store Access

Services access each other via Parameter Store:

```bash
# Usage Tracking exposes:
/happyfamily/dev/usage-tracking/redis/endpoint
/happyfamily/dev/usage-tracking/redis/port

# Auth Service can read these parameters:
aws ssm get-parameter --name "/happyfamily/dev/usage-tracking/redis/endpoint"
```

### Security Group References

Services reference each other's security groups:

```yaml
# Auth service allows access from usage tracking Lambda
SecurityGroupIngress:
  - SourceSecurityGroupId: 
      Fn::ImportValue: "usage-tracking-dev-lambda-sg"
```

### CloudFormation Exports/Imports

Key resources are exported for cross-service access:

```yaml
# Usage tracking exports Redis security group
Outputs:
  RedisSecurityGroupId:
    Export:
      Name: !Sub '${AWS::StackName}-redis-sg'

# Auth service imports it
SourceSecurityGroupId:
  Fn::ImportValue: !Sub '${UsageTrackingStackName}-redis-sg'
```

## Parameter File Management

### File Structure

```
shared-resources/parameters/
├── usage-tracking-dev-parameters.json
├── usage-tracking-prod-parameters.json
├── auth-service-dev-parameters.json
├── auth-service-prod-parameters.json
├── api-gateway-dev-parameters.json
└── api-gateway-prod-parameters.json
```

### Parameter Updates

Update parameter files before deployment:

```json
{
  "ParameterKey": "UsageTrackingStackName",
  "ParameterValue": "usage-tracking-dev"
}
```

## Cost Management

### Per-Service Budgets

Each service maintains cost allocation tags:

```yaml
Tags:
  - Key: Component
    Value: auth-service
  - Key: Service  
    Value: postgresql
  - Key: Environment
    Value: dev
```

### Shared Resource Costs

Some resources are shared between services:
- **Redis**: Shared between usage-tracking and auth-service
- **VPC**: Existing infrastructure referenced by all services
- **Parameter Store**: Cross-service configuration storage

## Monitoring Strategy

### Service-Specific Dashboards

Each service creates its own dashboard with relevant metrics:

```yaml
DashboardName: !Sub 'auth-service-${Environment}'
```

### Cross-Service Dashboard

Monitoring service creates aggregate dashboard showing:
- Request rates across all services
- Error rates by service
- Resource utilization
- Cost trends

## Troubleshooting

### Dependency Errors

If a service fails to deploy due to missing dependencies:

```bash
# Check if dependency exists
aws cloudformation describe-stacks --stack-name usage-tracking-dev

# Deploy dependency first
./scripts/deploy-service.sh usage-tracking dev deploy

# Then deploy dependent service
./scripts/deploy-service.sh auth-service dev deploy
```

### Parameter Store Issues

If services can't access cross-service parameters:

```bash
# Check parameter exists
aws ssm get-parameter --name "/happyfamily/dev/usage-tracking/redis/endpoint"

# Check IAM permissions in dependent service role
```

### Security Group References

If security group imports fail:

```bash
# Check if source stack exports the security group
aws cloudformation list-exports --query 'Exports[?Name==`usage-tracking-dev-redis-sg`]'

# Verify the export name matches the import
```

## Best Practices

### Development Workflow

1. **Test individually**: Deploy and test each service separately in dev
2. **Integration testing**: Deploy all services to dev and test interactions
3. **Production deployment**: Deploy to prod only after dev validation
4. **Rollback plan**: Keep previous service versions for quick rollback

### Parameter Management

1. **Keep parameters in sync**: Update all environment parameter files consistently
2. **Version control**: All parameter files should be in git
3. **Secrets handling**: Use AWS Secrets Manager for sensitive data
4. **Environment isolation**: Never share parameters between dev/prod

### Cost Optimization

1. **Monitor cross-service costs**: Use consolidated billing tags
2. **Right-size shared resources**: Redis cluster serves multiple services
3. **Environment-specific sizing**: Use smaller instances in dev
4. **Cleanup unused resources**: Delete services when not needed

## Example: Adding a New Service

To add a new service (e.g., notification-service):

1. **Create template**: `cloudformation/notification-service-infrastructure.yaml`
2. **Create parameters**: `shared-resources/parameters/notification-service-{env}-parameters.json`
3. **Update deployment script**: Add to `SERVICES` array and `SERVICE_ORDER`
4. **Define dependencies**: Reference other services via imports/parameters
5. **Test deployment**: Deploy to dev first
6. **Update documentation**: Add to this guide