# Multi-Service Infrastructure Architecture

## Overview

As you add more services, we'll follow a modular approach where each service has its own CloudFormation template but can reference shared resources and other services.

## Directory Structure

```
happyfamily-infra/
├── cloudformation/
│   ├── shared-infrastructure.yaml           # VPC, security groups, shared resources
│   ├── usage-tracking-infrastructure.yaml   # Current: TimeStream + Redis
│   ├── auth-service-infrastructure.yaml     # Example: Authentication service
│   ├── api-gateway-infrastructure.yaml      # API Gateway + routing
│   └── monitoring-infrastructure.yaml       # Cross-service monitoring
├── shared-resources/
│   ├── parameters/
│   │   ├── shared-dev-parameters.json       # Shared resources for dev
│   │   ├── shared-prod-parameters.json      # Shared resources for prod
│   │   ├── usage-tracking-dev-parameters.json
│   │   ├── usage-tracking-prod-parameters.json
│   │   ├── auth-service-dev-parameters.json
│   │   └── auth-service-prod-parameters.json
├── scripts/
│   ├── deploy-service.sh                    # Deploy individual service
│   ├── deploy-all.sh                        # Deploy all services in order
│   └── blue-green-deploy.sh                # Enhanced for multi-service
└── docs/
    ├── deployment-order.md                  # Service dependency order
    └── cross-service-integration.md         # How services connect
```

## Service Integration Patterns

### 1. Parameter Store Integration (Recommended)

Services discover each other via Parameter Store paths:

```
/happyfamily/{environment}/shared/vpc-id
/happyfamily/{environment}/shared/private-subnet-ids
/happyfamily/{environment}/usage-tracking/redis/endpoint
/happyfamily/{environment}/auth-service/database/endpoint
/happyfamily/{environment}/api-gateway/domain-name
```

### 2. CloudFormation Exports (Alternative)

Services export key values for other services to import:

```yaml
# Export from usage-tracking
Outputs:
  RedisEndpoint:
    Export:
      Name: !Sub 'usage-tracking-${Environment}-redis-endpoint'

# Import in auth-service
Parameters:
  CacheEndpoint:
    Type: String
    Default: !ImportValue !Sub 'usage-tracking-${Environment}-redis-endpoint'
```

### 3. Shared Parameter Files

Common resources referenced across services:

```json
// shared-dev-parameters.json
[
  {
    "ParameterKey": "Environment",
    "ParameterValue": "dev"
  },
  {
    "ParameterKey": "ExistingVPCId", 
    "ParameterValue": "vpc-00117ef53e7493b75"
  }
]
```

## Deployment Orchestration

### Service Dependencies

```mermaid
graph TD
    A[Shared Infrastructure] --> B[Usage Tracking]
    A --> C[Auth Service]
    B --> D[API Gateway]
    C --> D
    D --> E[Monitoring]
```

### Deployment Order

1. **Shared Infrastructure** (if created)
2. **Core Services** (Usage Tracking, Auth Service) - parallel
3. **Integration Services** (API Gateway)
4. **Monitoring** (Cross-service dashboards)

## Cross-Service Security

### Security Group References

Services reference each other's security groups:

```yaml
# In auth-service template
SecurityGroupIngress:
  - IpProtocol: tcp
    FromPort: 5432
    ToPort: 5432
    SourceSecurityGroupId: !ImportValue 'usage-tracking-dev-lambda-sg'
    Description: Allow usage tracking Lambda access
```

### IAM Cross-Service Access

```yaml
# Auth service can read usage tracking parameters
Policies:
  - PolicyName: UsageTrackingParameterAccess
    PolicyDocument:
      Statement:
        - Effect: Allow
          Action:
            - ssm:GetParameter
            - ssm:GetParameters
          Resource: 
            - !Sub 'arn:aws:ssm:${AWS::Region}:${AWS::AccountId}:parameter/happyfamily/${Environment}/usage-tracking/*'
```

## Service-to-Service Communication

### Redis Sharing

Multiple services can share the same Redis instance:

```yaml
# Both services get Redis access via Parameter Store
Environment:
  - Name: REDIS_ENDPOINT
    Value: !Sub '{{resolve:ssm:/happyfamily/${Environment}/usage-tracking/redis/endpoint}}'
  - Name: REDIS_PORT  
    Value: !Sub '{{resolve:ssm:/happyfamily/${Environment}/usage-tracking/redis/port}}'
```

### Database Separation

Each service should have its own database but can share infrastructure:

```yaml
# Auth service gets its own RDS instance
AuthDatabase:
  Type: AWS::RDS::DBInstance
  Properties:
    DBSubnetGroupName: !Ref SharedDBSubnetGroup  # Shared
    VPCSecurityGroups: 
      - !Ref AuthServiceDBSecurityGroup          # Service-specific
```

## Cost Management

### Shared Cost Allocation

```yaml
# Consistent tagging across all services
Tags:
  - Key: Environment
    Value: !Ref Environment
  - Key: Component
    Value: auth-service  # Service-specific
  - Key: CostCenter
    Value: infrastructure
  - Key: Name
    Value: !Sub 'auth-db-${Environment}'
  - Key: Service
    Value: postgresql
```

### Consolidated Budgets

```yaml
# Monitor costs across all services
ServicesBudget:
  Type: AWS::Budgets::Budget
  Properties:
    Budget:
      BudgetName: !Sub 'happyfamily-services-${Environment}'
      CostFilters:
        TagKey:
          - Component
        TagValue:
          - usage-tracking
          - auth-service
          - api-gateway
```

## Monitoring Integration

### Cross-Service Dashboard

```yaml
# Single dashboard showing all services
HappyFamilyDashboard:
  Type: AWS::CloudWatch::Dashboard
  Properties:
    DashboardName: !Sub 'happyfamily-overview-${Environment}'
    DashboardBody: !Sub |
      {
        "widgets": [
          {
            "type": "metric",
            "properties": {
              "metrics": [
                ["HappyFamily/UsageTracking", "ActiveConnections"],
                ["HappyFamily/AuthService", "LoginAttempts"],
                ["HappyFamily/ApiGateway", "RequestCount"]
              ],
              "title": "Service Overview"
            }
          }
        ]
      }
```

## Next Steps

1. **Create shared infrastructure template** (optional - can use existing VPC references)
2. **Add your first new service** using the pattern shown
3. **Update deployment scripts** to handle multiple services
4. **Set up cross-service monitoring**

Would you like me to create an example auth service template to demonstrate this pattern?