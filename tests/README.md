# Infrastructure Testing Suite

This directory contains automated tests for the HappyFamily shared data infrastructure using AWS Systems Manager (SSM) to test private resources from within the VPC.

## Test Scripts

### Core Tests

1. **`validate_parameter_store.sh`** - Tests Parameter Store configuration
   - Verifies all expected parameters exist
   - Validates parameter value formats
   - Tests bulk parameter retrieval

2. **`validate_security_groups.sh`** - Tests security group rules
   - Validates Redis access rules from application services
   - Checks VPC endpoint security configuration
   - Ensures no unintended public access

3. **`validate_redis_connectivity.sh`** - Tests Redis connectivity via SSM
   - Connects to Redis from within VPC using SSM
   - Tests basic Redis operations (PING, SET, GET)
   - Requires running instance in VPC with SSM agent

4. **`validate_timestream_access.sh`** - Tests TimeStream access via SSM
   - Tests TimeStream database and table access
   - Validates query permissions
   - Requires running instance in VPC with appropriate IAM role

5. **`comprehensive_validation.sh`** - Orchestrates all tests
   - Runs all tests in logical order
   - Provides summary reporting
   - Handles missing test infrastructure gracefully

## Usage

### Individual Tests
```bash
# Test Parameter Store
./tests/validate_parameter_store.sh shared-data-prod prod

# Test Redis connectivity (requires VPC instance)
./tests/validate_redis_connectivity.sh shared-data-prod

# Test TimeStream access (requires VPC instance with IAM role)
./tests/validate_timestream_access.sh shared-data-prod

# Test security groups
./tests/validate_security_groups.sh shared-data-prod
```

### Comprehensive Testing
```bash
# Run all tests
./tests/comprehensive_validation.sh shared-data-prod prod
```

### TaskCat Integration
```bash
# Install TaskCat
pip install taskcat

# Run infrastructure tests with deployment
taskcat test run

# Run specific test
taskcat test run --test-names shared-data-prod

# Keep resources after testing for inspection
taskcat test run --no-delete
```

## Test Architecture

### SSM-Based Testing Strategy

The tests use AWS Systems Manager (SSM) to execute commands on EC2 instances within your VPC, allowing testing of private resources:

```
┌─────────────────┐    ┌──────────────────┐    ┌─────────────────┐
│   Test Script   │───▶│   SSM Command    │───▶│  VPC Instance   │
│  (Your laptop  │    │                  │    │                 │
│   or CI/CD)     │    │                  │    │  Tests Redis    │
└─────────────────┘    └──────────────────┘    │  Tests TimeStream│
                                               └─────────────────┘
```

### Requirements

For SSM-based tests to work, you need:

1. **Running EC2 instance in your VPC** (ECS instances work well)
2. **SSM Agent installed** (pre-installed on Amazon Linux 2)
3. **Appropriate IAM roles** for TimeStream and Redis access
4. **Network connectivity** from instance to Redis/TimeStream

### Fallback Behavior

If no suitable instances are found or SSM is unavailable:
- Parameter Store and Security Group tests still run
- Redis and TimeStream connectivity tests are skipped
- Tests fail gracefully with warnings

## Test Results

### Success Indicators
- ✅ All parameters present and correctly formatted
- ✅ Security groups configured with proper access rules
- ✅ Redis responds to PING and basic operations
- ✅ TimeStream database and table accessible

### Common Issues
- ❌ Missing Parameter Store values (deployment incomplete)
- ❌ Security group rules blocking access
- ⚠️ No test instances available (normal for fresh deployment)
- ⚠️ SSM agent not running or misconfigured

## CI/CD Integration

### GitHub Actions Example
```yaml
- name: Test Infrastructure
  env:
    AWS_ACCESS_KEY_ID: ${{ secrets.AWS_ACCESS_KEY_ID }}
    AWS_SECRET_ACCESS_KEY: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
    AWS_REGION: us-west-2
  run: |
    # Deploy and test
    taskcat test run --no-delete
    
    # Run additional validation
    ./tests/comprehensive_validation.sh shared-data-prod prod
```

### Local Development
```bash
# Quick validation after deployment
./scripts/deploy-service.sh shared-data prod deploy
./tests/comprehensive_validation.sh shared-data-prod prod
```

## Test Coverage

| Component | Test Coverage | Method |
|-----------|---------------|---------|
| Parameter Store | ✅ Complete | Direct AWS API |
| Security Groups | ✅ Complete | Direct AWS API |
| Redis Connectivity | ✅ Complete | SSM + redis-cli |
| TimeStream Access | ✅ Complete | SSM + AWS CLI |
| VPC Endpoints | ✅ Partial | Security group validation |
| IAM Permissions | ✅ Implicit | Through service access tests |

## Extending Tests

### Adding New Tests
1. Create new test script in `tests/` directory
2. Follow naming pattern: `validate_*.sh`
3. Add to `comprehensive_validation.sh`
4. Update `.taskcat.yml` if needed

### Test Script Template
```bash
#!/bin/bash
set -euo pipefail

STACK_NAME="${1:-shared-data-prod}"
REGION="${AWS_REGION:-us-west-2}"

log() { echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1"; }
error() { echo "[ERROR] $1" >&2; exit 1; }

main() {
  log "=== Testing [Component Name] ==="
  # Test implementation here
  log "✅ [Component Name] test passed"
}

main "$@"
```

This testing suite ensures your infrastructure is properly configured and accessible before you start using it in production.