# Migration Guide: From Minimal to Comprehensive Infrastructure Management

This document outlines the strategy for migrating from the current minimal integration approach (referencing existing infrastructure) to comprehensive infrastructure management (managing all infrastructure in this repository).

## Current State: Minimal Integration

Currently, our usage tracking infrastructure references existing resources:

- **VPC, Subnets, Security Groups**: Referenced by ID in parameters
- **ECS Cluster**: Referenced but not managed
- **RDS, EFS, ALB**: Completely separate, not referenced

**Benefits:**
- ✅ Low risk deployment
- ✅ Separation of concerns
- ✅ No disruption to existing services

## Target State: Comprehensive Management

Future state where this repository manages all infrastructure:

- **Network Infrastructure**: VPC, subnets, security groups, NAT gateway
- **Compute Infrastructure**: ECS cluster, task definitions, services
- **Database Infrastructure**: RDS, EFS
- **Load Balancing**: Application Load Balancer, target groups
- **Usage Tracking**: TimeStream, Redis (already managed)

**Benefits:**
- ✅ Single source of truth for infrastructure
- ✅ Version controlled infrastructure changes
- ✅ Consistent deployment across environments
- ✅ Better dependency management

## Migration Strategy

### Phase 1: Import Existing Resources (Current)
✅ **Completed** - Reference existing infrastructure via parameters

### Phase 2: Gradual Resource Import
Incrementally import existing resources into CloudFormation management:

1. **Network Resources First**
   - Import VPC, subnets, security groups
   - Least risky as these rarely change

2. **Load Balancer Resources**
   - Import ALB, target groups, listeners
   - Moderate risk, can be tested thoroughly

3. **Database Resources Last**
   - Import RDS, EFS
   - Highest risk, requires careful planning

### Phase 3: Service Integration
Migrate ECS services to be managed by CloudFormation:

1. **Task Definitions**
   - Create CloudFormation-managed task definitions
   - Gradually migrate services to use new definitions

2. **ECS Services**
   - Import existing services or recreate with CloudFormation
   - Use blue/green deployment for zero downtime

### Phase 4: Full Automation
Complete infrastructure as code:

1. **CI/CD Integration**
   - Automated testing of infrastructure changes
   - Staged deployments across environments

2. **Environment Parity**
   - Identical infrastructure across dev/staging/prod
   - Automated environment provisioning

## Implementation Steps

### Step 1: Create Import Templates

Create CloudFormation templates that import existing resources:

```yaml
# network-infrastructure.yaml
Resources:
  ImportedVPC:
    Type: AWS::EC2::VPC
    Properties:
      # Import existing VPC
      # Use existing resource ID from parameters
```

### Step 2: Update Parameter Structure

Modify our shared variables approach to support both modes:

```yaml
# shared-resources/parameters/migration-config.yaml
ManagementMode:
  Current: "reference"  # reference | import | create
  Target: "create"
  
Resources:
  VPC:
    ManagementMode: "reference"
    ExistingId: "vpc-00117ef53e7493b75"
    # Future: remove ExistingId, add creation parameters
```

### Step 3: Dual-Mode Templates

Create templates that can operate in both reference and management modes:

```yaml
Conditions:
  CreateVPC: !Equals [!Ref VPCManagementMode, "create"]
  ImportVPC: !Equals [!Ref VPCManagementMode, "import"] 
  ReferenceVPC: !Equals [!Ref VPCManagementMode, "reference"]

Resources:
  # Conditional resource creation based on management mode
  ManagedVPC:
    Type: AWS::EC2::VPC
    Condition: CreateVPC
    Properties:
      CidrBlock: !Ref VPCCidrBlock
      
  ImportedVPC:
    Type: AWS::EC2::VPC
    Condition: ImportVPC
    Properties:
      # Import configuration
```

### Step 4: Migration Execution

1. **Test in Development**
   - Deploy parallel infrastructure in dev
   - Test all functionality with new infrastructure
   - Validate monitoring and alerting

2. **Staged Production Migration**
   - Import resources during maintenance window
   - Validate no configuration drift
   - Roll back plan if issues arise

3. **Cleanup Legacy References**
   - Remove parameter files with resource IDs
   - Update documentation
   - Archive legacy configuration

## Risk Mitigation

### 1. Resource Import Risks
- **Configuration Drift**: Imported resources may not match CloudFormation expectations
- **Mitigation**: Use CloudFormation drift detection before import

### 2. Service Disruption Risks
- **ECS Service Updates**: Changes to task definitions can cause service restarts
- **Mitigation**: Use blue/green deployments, schedule during maintenance windows

### 3. Database Migration Risks
- **RDS Parameter Changes**: CloudFormation might change database settings
- **Mitigation**: Careful parameter mapping, test in non-production first

### 4. Network Changes
- **Security Group Modifications**: Could break existing connectivity
- **Mitigation**: Import without changes first, validate all existing rules

## Rollback Strategy

Each migration phase should have a rollback plan:

1. **Resource Import Rollback**
   - Remove imported resources from CloudFormation
   - Revert to parameter-based references
   - Validate services still function

2. **Service Migration Rollback**
   - Revert ECS services to previous task definitions
   - Use existing deployment mechanisms
   - Restore previous auto-scaling configurations

## Timeline and Dependencies

### Phase 1: Current (Completed)
- ✅ Minimal integration with existing infrastructure
- ✅ TimeStream and Redis managed by CloudFormation

### Phase 2: Network Import (2-4 weeks)
- Import VPC, subnets, security groups
- Dependencies: Thorough testing, configuration validation

### Phase 3: Load Balancer Import (1-2 weeks)
- Import ALB, target groups, listeners
- Dependencies: Phase 2 completion, service testing

### Phase 4: Database Import (2-3 weeks)
- Import RDS, EFS
- Dependencies: Extensive testing, backup verification

### Phase 5: Service Migration (3-4 weeks)
- Migrate ECS services to CloudFormation
- Dependencies: All previous phases, blue/green deployment setup

## Benefits Realization

### Immediate Benefits (Phase 2-3)
- Infrastructure version control
- Consistent security group management
- Automated compliance checking

### Medium-term Benefits (Phase 4-5)
- Complete infrastructure reproducibility
- Automated disaster recovery
- Environment provisioning automation

### Long-term Benefits
- Infrastructure testing and validation
- Cost optimization through infrastructure analysis
- Compliance automation and reporting

## Success Criteria

1. **Zero Service Disruption**
   - All migrations complete without user-facing downtime
   - No data loss during database resource imports

2. **Configuration Parity**
   - Imported resources maintain identical configuration
   - No security or functionality regressions

3. **Operational Efficiency**
   - Faster environment provisioning
   - Reduced manual infrastructure management
   - Improved change tracking and approval processes

This migration strategy provides a low-risk path to comprehensive infrastructure management while maintaining the benefits of our current minimal integration approach.