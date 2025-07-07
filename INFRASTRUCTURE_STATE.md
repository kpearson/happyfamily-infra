# Infrastructure State

*Last Updated: 2025-07-06*

## Current Deployments

### Redis Infrastructure

- **Stack Name**: `shared-data-prod`  
- **Status**: ✅ DEPLOYED AND ACCESSIBLE
- **Region**: us-west-2
- **Environment**: prod
- **Node Type**: cache.t3.micro
- **Deployed**: 2025-07-03

**Configuration**:

- Single node Redis cluster
- No encryption (cost optimization)
- Port 6379  
- No password authentication
- Private subnet deployment (data subnets)

**Outputs**:

- Redis Endpoint: `shared-data-prod.3ncpvz.ng.0001.usw2.cache.amazonaws.com`
- Redis Port: `6379`
- Redis Security Group: `sg-0c063e9b49f53244f`

### ECS Integration Status

- **OpenWebUI**: ✅ FULLY OPERATIONAL with Redis connectivity
- **Bedrock Gateway**: ❌ NOT CONFIGURED (needs Redis env vars)

## MAJOR BREAKTHROUGH: Redis Connectivity SOLVED (July 6, 2025)

### The Real Problem: Security Group Mismatch

After extensive troubleshooting, the root cause was **security group misconfiguration**:

**Issue**:

- Redis security group allowed: `sg-0e61f0e5bbb80db41` (old OpenWebUI security group)
- WebUI actually uses: `sg-071faa0f7bda35602` (HappyFamily-ECSInstanceSG-prod)
- **Result**: Silent connection hangs when REDIS_URL was present

**Symptoms**:

- ✅ App works fine WITHOUT REDIS_URL
- ❌ App hangs during startup WITH REDIS_URL
- No error messages (classic security group denial pattern)

**Solution Applied**:

```bash
# Added actual WebUI security group to Redis ingress rules
aws ec2 authorize-security-group-ingress \
  --group-id sg-0c063e9b49f53244f \
  --protocol tcp \
  --port 6379 \
  --source-group sg-071faa0f7bda35602
```

### Implementation Divergence from Original Plan

**Original Plan (docs/simplified-cognito-bedrock-limits.md)**:

- Assumed security groups would be correctly configured
- Focused on application-level Redis integration
- Expected straightforward environment variable addition

**Actual Implementation Challenges**:

1. **Security Group Discovery**: CloudFormation parameters referenced old security groups
2. **Multi-Stack Coordination**: shared-data-infrastructure.yaml used outdated WebUI security group references
3. **Infrastructure Archaeology**: Had to identify actual deployed security groups vs. assumed ones

**Current Architecture Reality**:

- WebUI runs on shared ECS cluster with `HappyFamily-ECSInstanceSG-prod`
- Redis security group manually updated to allow actual WebUI security group
- Both REDIS_ENDPOINT, REDIS_PORT, and REDIS_URL now available to application

### Current WebUI Service Configuration

- **Stack Name**: `webui-service-prod`
- **Status**: ✅ DEPLOYED with Redis connectivity
- **Task Definition**: Latest revision with REDIS_URL working
- **Health Checks**: Standardized to `/health` endpoint (both container and target group)
- **Resources**: 512 CPU, 768 MB memory (optimal for t3.small instances)
- **Task Definition Preservation**: UpdateReplacePolicy: Retain (prevents rollback deletion)

### Security Group Configuration (RESOLVED)

```bash
# Redis Security Group (sg-0c063e9b49f53244f) now allows:
- sg-0e61f0e5bbb80db41 (legacy OpenWebUI - from CF template)
- sg-043848c98935f6580 (Bedrock Gateway - from CF template)  
- sg-071faa0f7bda35602 (actual WebUI ECS instances - manually added)
```

### Environment Variables Successfully Configured

```bash
# Redis connectivity (all working)
REDIS_ENDPOINT=shared-data-prod.3ncpvz.ng.0001.usw2.cache.amazonaws.com
REDIS_PORT=6379
REDIS_URL=redis://shared-data-prod.3ncpvz.ng.0001.usw2.cache.amazonaws.com:6379/0

# Application configuration via SSM Parameter Store (/prod/webui/*)
# Total: 41 environment variables including all Redis configuration
```

## Next Steps (Updated Based on Current Progress)

### Immediate (Ready to implement)

1. ✅ Redis infrastructure fully operational
2. ✅ WebUI can connect to Redis via REDIS_URL
3. 🔄 Monitor `/health` endpoint deployment completion
4. **READY**: Begin implementing backend usage tracking per simplified-cognito-bedrock-limits.md

### Backend Integration (Next Session)

1. **Add Redis client to WebUI application** - infrastructure is ready
2. **Implement usage counter logic** as described in simplified plan
3. **Test actual Redis operations** from running application
4. **Add usage limit checks** to Bedrock API calls

### Infrastructure Improvements (Lower Priority)

1. Fix shared-data-infrastructure.yaml to reference correct WebUI security group
2. Optimize NAT Gateway usage (remove from data subnets, ~$45/month savings)
3. Configure Bedrock Gateway service with Redis access

### Documentation Updates Needed

1. Update shared-data-infrastructure.yaml template with correct security group references
2. Document security group discovery process for future services
3. Create runbook for multi-stack security group coordination

## Cost Optimization Opportunity Identified

- **Current**: Paying for NAT Gateway on data subnets (~$45/month unnecessary)
- **Recommendation**: Remove NAT from data subnet route tables (Redis doesn't need internet)
- **Savings**: ~$45/month with no functionality impact

## Key Lessons Learned

1. **Security groups are infrastructure, not configuration** - must be verified at deployment level
2. **CloudFormation parameters != actual deployed resources** - always validate actual state
3. **Silent connection hangs = security group denials** - classic AWS networking pattern
4. **Multi-stack deployments require careful security group coordination**

---

**Status**: 🎉 **REDIS CONNECTIVITY FULLY OPERATIONAL** - Ready for application-level usage tracking implementation

## Commands to Check State

```bash
# Get current stack status
aws cloudformation describe-stacks --stack-name shared-data-prod --region us-west-2 --profile claude

# Get Redis endpoint
aws cloudformation describe-stacks --stack-name shared-data-prod --region us-west-2 --profile claude --query 'Stacks[0].Outputs[?OutputKey==`RedisEndpoint`].OutputValue' --output text

# Run infrastructure validation
./scripts/get-infra-state.sh
```
