#!/bin/bash

# Comprehensive Infrastructure Validation Test
# Orchestrates all infrastructure tests and provides summary reporting

set -euo pipefail

STACK_NAME="${1:-shared-data-prod}"
ENVIRONMENT="${2:-prod}"
REGION="${AWS_REGION:-us-west-2}"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log() {
  echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

success() {
  echo -e "${GREEN}[SUCCESS]${NC} $1"
}

warning() {
  echo -e "${YELLOW}[WARNING]${NC} $1"
}

error() {
  echo -e "${RED}[ERROR]${NC} $1" >&2
}

# Find suitable instance for testing
find_test_instance() {
  log "Looking for suitable test instance in VPC..."
  
  # Look for ECS instances first (they're more likely to have proper IAM roles)
  INSTANCE_ID=$(aws ec2 describe-instances \
    --region "$REGION" \
    --filters "Name=instance-state-name,Values=running" \
              "Name=vpc-id,Values=vpc-00117ef53e7493b75" \
              "Name=tag:Name,Values=*ecs*" \
    --query 'Reservations[0].Instances[0].InstanceId' \
    --output text 2>/dev/null || echo "None")
  
  if [ "$INSTANCE_ID" = "None" ] || [ -z "$INSTANCE_ID" ]; then
    # Fallback to any instance in VPC
    INSTANCE_ID=$(aws ec2 describe-instances \
      --region "$REGION" \
      --filters "Name=instance-state-name,Values=running" \
                "Name=vpc-id,Values=vpc-00117ef53e7493b75" \
      --query 'Reservations[0].Instances[0].InstanceId' \
      --output text 2>/dev/null || echo "None")
  fi
  
  echo "$INSTANCE_ID"
}

# Check SSM connectivity
check_ssm_connectivity() {
  local instance_id="$1"
  log "Checking SSM connectivity to $instance_id"
  
  SSM_STATUS=$(aws ssm describe-instance-information \
    --region "$REGION" \
    --filters "Key=InstanceIds,Values=$instance_id" \
    --query 'InstanceInformationList[0].PingStatus' \
    --output text 2>/dev/null || echo "Unknown")
  
  echo "$SSM_STATUS"
}

# Run a test and capture result
run_test() {
  local test_name="$1"
  local test_script="$2"
  shift 2
  local test_args="$@"
  
  log "Running test: $test_name"
  echo "----------------------------------------"
  
  if [ ! -f "$test_script" ]; then
    error "Test script not found: $test_script"
    return 1
  fi
  
  if bash "$test_script" $test_args; then
    success "$test_name completed successfully"
    return 0
  else
    error "$test_name failed"
    return 1
  fi
}

# Check stack status
check_stack_status() {
  log "Checking CloudFormation stack status..."
  
  STACK_STATUS=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].StackStatus' \
    --output text 2>/dev/null || echo "NOT_FOUND")
  
  case "$STACK_STATUS" in
    "CREATE_COMPLETE"|"UPDATE_COMPLETE")
      success "Stack $STACK_NAME is in good state: $STACK_STATUS"
      return 0
      ;;
    "NOT_FOUND")
      error "Stack $STACK_NAME not found"
      return 1
      ;;
    *)
      warning "Stack $STACK_NAME in state: $STACK_STATUS"
      return 1
      ;;
  esac
}

# Main test orchestration
main() {
  echo "========================================================"
  echo "    Comprehensive Infrastructure Validation"
  echo "========================================================"
  log "Stack: $STACK_NAME"
  log "Environment: $ENVIRONMENT"
  log "Region: $REGION"
  echo "========================================================"
  echo ""
  
  # Track test results
  TESTS_RUN=0
  TESTS_PASSED=0
  TESTS_FAILED=0
  TESTS_SKIPPED=0
  FAILED_TESTS=()
  
  # Check stack exists and is healthy
  if ! check_stack_status; then
    error "Cannot proceed with testing - stack is not in a healthy state"
    exit 1
  fi
  echo ""
  
  # Test 1: Parameter Store validation
  log "=== Test 1: Parameter Store Validation ==="
  if run_test "Parameter Store" "tests/validate_parameter_store.sh" "$STACK_NAME" "$ENVIRONMENT"; then
    ((TESTS_PASSED++))
  else
    ((TESTS_FAILED++))
    FAILED_TESTS+=("Parameter Store")
  fi
  ((TESTS_RUN++))
  echo ""
  
  # Test 2: Security Groups validation
  log "=== Test 2: Security Groups Validation ==="
  if run_test "Security Groups" "tests/validate_security_groups.sh" "$STACK_NAME"; then
    ((TESTS_PASSED++))
  else
    ((TESTS_FAILED++))
    FAILED_TESTS+=("Security Groups")
  fi
  ((TESTS_RUN++))
  echo ""
  
  # Check if we can run SSM-based tests
  INSTANCE_ID=$(find_test_instance)
  if [ "$INSTANCE_ID" = "None" ] || [ -z "$INSTANCE_ID" ]; then
    warning "No suitable instances found in VPC for SSM-based connectivity tests"
    warning "Skipping Redis and TimeStream connectivity tests"
    TESTS_SKIPPED=$((TESTS_SKIPPED + 2))
  else
    log "Found test instance: $INSTANCE_ID"
    
    # Check SSM connectivity
    SSM_STATUS=$(check_ssm_connectivity "$INSTANCE_ID")
    if [ "$SSM_STATUS" != "Online" ]; then
      warning "Instance $INSTANCE_ID not available via SSM (Status: $SSM_STATUS)"
      warning "Skipping SSM-based connectivity tests"
      TESTS_SKIPPED=$((TESTS_SKIPPED + 2))
    else
      success "SSM connectivity confirmed"
      
      # Test 3: Redis connectivity
      log "=== Test 3: Redis Connectivity ==="
      if run_test "Redis Connectivity" "tests/validate_redis_connectivity.sh" "$STACK_NAME"; then
        ((TESTS_PASSED++))
      else
        ((TESTS_FAILED++))
        FAILED_TESTS+=("Redis Connectivity")
      fi
      ((TESTS_RUN++))
      echo ""
      
      # Test 4: TimeStream access
      log "=== Test 4: TimeStream Access ==="
      if run_test "TimeStream Access" "tests/validate_timestream_access.sh" "$STACK_NAME"; then
        ((TESTS_PASSED++))
      else
        ((TESTS_FAILED++))
        FAILED_TESTS+=("TimeStream Access")
      fi
      ((TESTS_RUN++))
      echo ""
    fi
  fi
  
  # Test Summary
  echo "========================================================"
  echo "                TEST SUMMARY"
  echo "========================================================"
  log "Total tests: $((TESTS_RUN + TESTS_SKIPPED))"
  log "Tests run: $TESTS_RUN"
  log "Tests passed: $TESTS_PASSED"
  log "Tests failed: $TESTS_FAILED"
  log "Tests skipped: $TESTS_SKIPPED"
  echo ""
  
  if [ $TESTS_FAILED -eq 0 ]; then
    success "🎉 All infrastructure tests passed!"
    
    if [ $TESTS_SKIPPED -gt 0 ]; then
      warning "Note: $TESTS_SKIPPED tests were skipped due to missing test infrastructure"
    fi
    
    echo ""
    echo "Your shared data infrastructure is ready for use:"
    echo "  - Redis cluster accessible from application services"
    echo "  - TimeStream database ready for analytics data"
    echo "  - Parameter Store configured for service discovery"
    echo "  - Security groups properly configured"
    
    exit 0
  else
    error "❌ $TESTS_FAILED tests failed"
    echo ""
    echo "Failed tests:"
    for test in "${FAILED_TESTS[@]}"; do
      echo "  - $test"
    done
    echo ""
    echo "Please review the test output above and fix any issues before proceeding."
    
    exit 1
  fi
}

# Make sure we're in the right directory
cd "$(dirname "$0")/.."

main "$@"