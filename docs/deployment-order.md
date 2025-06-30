# Service Deployment Order

This document defines the deployment order and dependencies for all services in the HappyFamily infrastructure.

## Current Service Dependencies

```mermaid
graph TD
    A[Shared Infrastructure] --> B[Usage Tracking]
    A --> C[Auth Service]
    B --> D[API Gateway]
    C --> D
    D --> E[Monitoring]
    
    style A fill:#e1f5fe
    style B fill:#f3e5f5
    style C fill:#fff3e0
    style D fill:#e8f5e8
    style E fill:#fce4ec
```

## Deployment Order

### 1. Shared Infrastructure (Optional - Currently Referenced)
- **Status**: Not yet implemented
- **Contains**: Common VPC references, shared security groups
- **Dependencies**: None
- **Current Approach**: Referenced via parameters

### 2. Core Services (Parallel Deployment Possible)

#### Shared Data Infrastructure
- **Template**: `cloudformation/shared-data-infrastructure.yaml`
- **Dependencies**: None (uses existing VPC references)
- **Resources Created**:
  - TimeStream database and table (analytics for all services)
  - Redis cluster (caching, rate limiting, sessions for all services)
  - Lambda execution IAM role
  - Security groups for service access
  - Parameter Store values for service discovery
- **Parameter Store Outputs**:
  ```
  /happyfamily/{env}/shared-data/redis/endpoint
  /happyfamily/{env}/shared-data/redis/port
  /happyfamily/{env}/shared-data/timestream/database
  /happyfamily/{env}/shared-data/timestream/table
  /happyfamily/{env}/shared-data/cognito/user-pool-id
  ```

#### Cognito Authentication (Future)
- **Template**: `cloudformation/cognito-infrastructure.yaml` (when ready to import)
- **Dependencies**: None 
- **Resources**: Import existing Cognito User Pool, Client, Custom Domain
- **Current Status**: Managed outside CloudFormation, referenced via parameters
- **Parameter Store Outputs** (when imported):
  ```
  /happyfamily/{env}/cognito/user-pool-id
  /happyfamily/{env}/cognito/user-pool-arn
  /happyfamily/{env}/cognito/client-id
  /happyfamily/{env}/cognito/domain
  ```

### 3. Integration Services

#### API Gateway Service (Future)
- **Template**: `cloudformation/api-gateway-infrastructure.yaml`
- **Dependencies**: Shared Data, Cognito
- **Resources**: API Gateway, custom domain, WAF rules
- **Reads from Parameter Store**:
  ```
  /happyfamily/{env}/shared-data/redis/endpoint
  /happyfamily/{env}/cognito/user-pool-id
  ```

### 4. Monitoring Services

#### Cross-Service Monitoring (Future)
- **Template**: `cloudformation/monitoring-infrastructure.yaml`
- **Dependencies**: All services (for complete monitoring)
- **Resources**: CloudWatch dashboards, SNS topics, alarms
- **Reads from Parameter Store**: All service endpoints and metrics

## Deployment Commands

### Deploy Individual Service
```bash
# Deploy shared data infrastructure to production
./scripts/deploy-service.sh shared-data prod deploy

# Preview changes before deployment
./scripts/deploy-service.sh shared-data prod preview

# Check service status
./scripts/deploy-service.sh shared-data prod status
```

### Deploy All Services
```bash
# Deploy all services in dependency order
./scripts/deploy-service.sh all prod deploy

# Check status of all services
./scripts/deploy-service.sh all prod status
```

### Delete Services (Reverse Order)
```bash
# Delete all services in reverse dependency order
./scripts/deploy-service.sh all prod delete

# Delete individual service
./scripts/deploy-service.sh usage-tracking prod delete
```

## Parameter File Structure

### Shared Parameters
- `shared-resources/parameters/shared-dev-parameters.json`
- `shared-resources/parameters/shared-prod-parameters.json`

Contains:
- VPC and subnet references
- Security group references
- Cognito User Pool references
- ECS cluster references

### Service-Specific Parameters
- `shared-resources/parameters/{service}-{env}-service-parameters.json`

Contains only service-specific configuration:
- Resource sizing (Redis node type, RDS instance class)
- Retention periods
- Feature flags

## Migration Strategy

### Phase 1: Current State ✅
- **Shared Data**: Deployed with external references (TimeStream + Redis)
- **Cognito**: Referenced but not managed (existing User Pool)
- **Integration**: Manual configuration

### Phase 2: Add New Services
```bash
# Import Cognito into CloudFormation (when ready)
./scripts/deploy-service.sh cognito dev deploy

# Add API gateway
./scripts/deploy-service.sh api-gateway dev deploy
```

### Phase 3: Import Existing Resources
- Import existing ECS services into CloudFormation
- Import existing databases
- Migrate to full infrastructure as code

## Service Discovery Pattern

Services discover each other through Parameter Store:

```python
import boto3

def get_redis_endpoint(environment):
    ssm = boto3.client('ssm')
    response = ssm.get_parameter(
        Name=f'/happyfamily/{environment}/shared-data/redis/endpoint'
    )
    return response['Parameter']['Value']
```

## Cross-Service Integration

### Redis Sharing
Multiple services can share the same Redis instance:

```yaml
# In ECS task definition
Environment:
  - Name: REDIS_ENDPOINT
    Value: !Sub '{{resolve:ssm:/happyfamily/${Environment}/shared-data/redis/endpoint}}'
  - Name: REDIS_PORT
    Value: !Sub '{{resolve:ssm:/happyfamily/${Environment}/shared-data/redis/port}}'
```

### Security Group Access
Services reference each other's security groups:

```yaml
SecurityGroupIngress:
  - IpProtocol: tcp
    FromPort: 5432
    ToPort: 5432
    SourceSecurityGroupId: !ImportValue 'shared-data-dev-lambda-sg'
    Description: Allow usage tracking Lambda access
```

## Rollback Strategy

### Automatic Rollback
CloudFormation provides automatic rollback on deployment failure.

### Manual Rollback
```bash
# Rollback to previous version
aws cloudformation cancel-update-stack --stack-name shared-data-prod

# Delete and redeploy
./scripts/deploy-service.sh shared-data prod delete
./scripts/deploy-service.sh shared-data prod deploy
```

## Troubleshooting

### Common Issues

1. **Parameter Store Access Denied**
   - Check IAM permissions for Parameter Store read access
   - Verify parameter paths match expected format

2. **Service Discovery Failures**
   - Ensure prerequisite services are deployed
   - Check Parameter Store values are populated

3. **Security Group Conflicts**
   - Verify security group references exist
   - Check VPC and subnet references are correct

### Debug Commands
```bash
# Check Parameter Store values
aws ssm get-parameters-by-path \
    --path "/happyfamily/prod/shared-data/" \
    --recursive

# Check stack events for errors
aws cloudformation describe-stack-events \
    --stack-name shared-data-prod

# Validate template before deployment
aws cloudformation validate-template \
    --template-body file://cloudformation/shared-data-infrastructure.yaml
```