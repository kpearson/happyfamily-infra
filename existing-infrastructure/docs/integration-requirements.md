# TimeStream and Redis Integration Requirements

Based on the survey of existing AWS infrastructure, this document outlines what needs to be integrated for TimeStream and Redis deployment.

## Current Infrastructure Summary

### Network Foundation ✅ Available
- **VPC**: `vpc-00117ef53e7493b75` (10.0.0.0/24)
- **Multi-AZ Design**: us-west-2a and us-west-2b
- **NAT Gateway**: `nat-015e7ef35e2324961` for private subnet internet access
- **Internet Gateway**: `igw-0c959af6fc75274b9`

### Subnet Strategy for New Services

#### Recommended Placement:
1. **Redis ElastiCache**: Deploy in Data subnets
   - `subnet-048b44df6f9ddf34a` (us-west-2a) - 10.0.0.96/28
   - `subnet-09dc83d5ac89fe87f` (us-west-2b) - 10.0.0.112/28
   
2. **VPC Endpoints** (for TimeStream): Public subnets
   - `subnet-0b1e60ee50098ff42` (us-west-2a) - 10.0.0.64/28
   - `subnet-0300fdc50d886fe77` (us-west-2b) - 10.0.0.80/28

### Security Groups for Integration

#### Existing Security Groups to Reference:
- **OpenWebUI Container**: `sg-0e61f0e5bbb80db41`
- **Bedrock Gateway Container**: `sg-043848c98935f6580`

#### New Security Groups Needed:
1. **Redis Security Group**
   - Allow port 6379 from OpenWebUI Container SG
   - Allow port 6379 from Bedrock Gateway Container SG
   - Allow port 6379 from any future Lambda functions

2. **TimeStream VPC Endpoint Security Group**
   - Allow HTTPS (443) from container security groups
   - Allow HTTPS (443) from Lambda execution role

## What Should Be Brought Into This CloudFormation Repo

### Option 1: Minimal Integration (Recommended)
Bring only the essential networking components needed for new services:

**Include:**
- VPC reference (`vpc-00117ef53e7493b75`)
- Data subnet references for Redis placement
- Existing security group references for access control
- NAT Gateway reference for internet access

**Don't Include:**
- ECS cluster (keep in existing deployment)
- RDS database (existing and separate concern)
- EFS file system (existing and separate concern)
- Application Load Balancer (existing and separate concern)

### Option 2: Comprehensive Integration
Bring all infrastructure into this repo for complete management:

**Include Everything:**
- All VPC infrastructure
- All security groups
- ECS cluster and services
- RDS database
- EFS file system
- Load balancers

### Recommendation: Option 1 (Minimal Integration)

**Rationale:**
1. **Separation of Concerns**: Keep existing application infrastructure separate from new usage tracking infrastructure
2. **Reduced Risk**: Don't disrupt existing working deployments
3. **Cleaner Architecture**: Usage tracking is a cross-cutting concern that should be independent
4. **Easier Management**: Changes to usage tracking won't affect core application infrastructure

## Required CloudFormation Template Structure

```yaml
# New template: usage-tracking-infrastructure.yaml
Parameters:
  # Reference existing infrastructure
  ExistingVPCId:
    Type: String
    Default: vpc-00117ef53e7493b75
  
  ExistingPrivateSubnetIds:
    Type: CommaDelimitedList
    Default: "subnet-048b44df6f9ddf34a,subnet-09dc83d5ac89fe87f"
  
  ExistingOpenWebUISecurityGroupId:
    Type: String
    Default: sg-0e61f0e5bbb80db41
  
  ExistingBedrockGatewaySecurityGroupId:
    Type: String
    Default: sg-043848c98935f6580

Resources:
  # Create NEW resources only:
  # - TimeStream Database and Table
  # - Redis ElastiCache cluster
  # - New security groups for Redis and TimeStream
  # - IAM roles for TimeStream access
  # - VPC endpoint for TimeStream
  # - CloudWatch dashboards and alarms
```

## Integration Points

### 1. ECS Task Definition Updates
The existing ECS services will need environment variables for:
```yaml
Environment:
  - Name: REDIS_ENDPOINT
    Value: !GetAtt RedisCluster.RedisEndpoint.Address
  - Name: REDIS_PORT
    Value: 6379
  - Name: TIMESTREAM_DATABASE
    Value: !Ref UsageTrackingDatabase
  - Name: TIMESTREAM_TABLE
    Value: !Ref TokenUsageTable
```

### 2. IAM Role Updates
Existing ECS task execution roles need additional policies:
```yaml
- PolicyName: TimestreamAccess
  PolicyDocument:
    Statement:
      - Effect: Allow
        Action:
          - timestream:WriteRecords
          - timestream:Select
          - timestream:DescribeEndpoints
        Resource: 
          - !GetAtt TokenUsageTable.Arn
          - !GetAtt UsageTrackingDatabase.Arn
```

### 3. Service Discovery Integration
Use existing AWS Cloud Map namespace (`bedrockforward.local`) for Redis service discovery.

## Next Steps

1. **Confirm Integration Approach**: Choose between minimal vs comprehensive integration
2. **Update Token Tracking Template**: Modify existing template to reference existing infrastructure
3. **Create Deployment Scripts**: Scripts that can reference existing infrastructure IDs
4. **Plan ECS Service Updates**: Strategy for updating existing services with new environment variables