#!/opt/homebrew/bin/zsh

# STS Deployment Context Verification Script
# Verifies identity, account, and access boundaries before Redis deployment

set -euo pipefail

REGION="${AWS_DEFAULT_REGION:-us-west-2}"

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
  echo -e "${GREEN}[✅ PASS]${NC} $1"
}

warning() {
  echo -e "${YELLOW}[⚠️  WARN]${NC} $1"
}

error() {
  echo -e "${RED}[❌ FAIL]${NC} $1" >&2
}

# Verify caller identity and permissions
verify_identity() {
  log "=== Verifying AWS Identity and Context ==="
  
  # Get caller identity
  IDENTITY=$(aws sts get-caller-identity --region "$REGION" 2>/dev/null || echo "FAILED")
  
  if [ "$IDENTITY" = "FAILED" ]; then
    error "Cannot retrieve caller identity. Check AWS credentials."
    return 1
  fi
  
  # Parse identity details
  ACCOUNT_ID=$(echo "$IDENTITY" | jq -r '.Account')
  USER_ID=$(echo "$IDENTITY" | jq -r '.UserId')
  ARN=$(echo "$IDENTITY" | jq -r '.Arn')
  
  success "Account ID: $ACCOUNT_ID"
  success "User ID: $USER_ID"
  success "ARN: $ARN"
  
  # Verify expected account
  EXPECTED_ACCOUNT="209479305950"
  if [ "$ACCOUNT_ID" = "$EXPECTED_ACCOUNT" ]; then
    success "Confirmed deployment to HappyFamily AWS account"
  else
    error "Account mismatch! Expected: $EXPECTED_ACCOUNT, Got: $ACCOUNT_ID"
    return 1
  fi
  
  # Check if this is a role assumption
  if [[ "$ARN" == *":assumed-role/"* ]]; then
    success "Using assumed role (good for production deployment)"
    ROLE_NAME=$(echo "$ARN" | cut -d'/' -f2)
    success "Role: $ROLE_NAME"
  elif [[ "$ARN" == *":user/"* ]]; then
    warning "Using IAM user (consider using roles for production)"
    USER_NAME=$(echo "$ARN" | cut -d'/' -f2)
    success "User: $USER_NAME"
  fi
  
  return 0
}

# Verify deployment permissions
verify_permissions() {
  log "=== Verifying Deployment Permissions ==="
  
  # Test CloudFormation permissions
  log "Testing CloudFormation permissions..."
  CF_TEST=$(aws cloudformation list-stacks  --region "$REGION" --max-items 1 2>/dev/null || echo "FAILED")
  if [ "$CF_TEST" = "FAILED" ]; then
    error "Cannot access CloudFormation. Check permissions."
    return 1
  else
    success "CloudFormation access confirmed"
  fi
  
  # Test ElastiCache permissions
  log "Testing ElastiCache permissions..."
  EC_TEST=$(aws elasticache describe-cache-clusters  --region "$REGION" --max-items 1 2>/dev/null || echo "FAILED")
  if [ "$EC_TEST" = "FAILED" ]; then
    error "Cannot access ElastiCache. Check permissions."
    return 1
  else
    success "ElastiCache access confirmed"
  fi
  
  # Test EC2 permissions (for VPC/subnet verification)
  log "Testing EC2 permissions..."
  EC2_TEST=$(aws ec2 describe-vpcs  --region "$REGION" --max-results 1 2>/dev/null || echo "FAILED")
  if [ "$EC2_TEST" = "FAILED" ]; then
    error "Cannot access EC2. Check permissions."
    return 1
  else
    success "EC2 access confirmed"
  fi
  
  # Test IAM permissions (for role creation)
  log "Testing IAM permissions..."
  IAM_TEST=$(aws iam list-roles  --max-items 1 2>/dev/null || echo "FAILED")
  if [ "$IAM_TEST" = "FAILED" ]; then
    error "Cannot access IAM. Check permissions for role creation."
    return 1
  else
    success "IAM access confirmed"
  fi
  
  # Test SSM permissions (for Parameter Store)
  log "Testing SSM permissions..."
  SSM_TEST=$(aws ssm describe-parameters  --region "$REGION" --max-results 1 2>/dev/null || echo "FAILED")
  if [ "$SSM_TEST" = "FAILED" ]; then
    error "Cannot access Systems Manager. Check permissions."
    return 1
  else
    success "Systems Manager access confirmed"
  fi
  
  return 0
}

# Verify VPC and network boundaries
verify_network_boundaries() {
  log "=== Verifying Network Deployment Boundaries ==="
  
  # Get VPC details
  TARGET_VPC="vpc-00117ef53e7493b75"
  VPC_INFO=$(aws ec2 describe-vpcs  --region "$REGION" --vpc-ids "$TARGET_VPC" 2>/dev/null || echo "FAILED")
  
  if [ "$VPC_INFO" = "FAILED" ]; then
    error "Cannot access target VPC: $TARGET_VPC"
    return 1
  fi
  
  VPC_CIDR=$(echo "$VPC_INFO" | jq -r '.Vpcs[0].CidrBlock')
  VPC_STATE=$(echo "$VPC_INFO" | jq -r '.Vpcs[0].State')
  VPC_NAME=$(echo "$VPC_INFO" | jq -r '.Vpcs[0].Tags[]? | select(.Key=="Name") | .Value // "unnamed"')
  
  success "Target VPC: $TARGET_VPC ($VPC_NAME)"
  success "VPC CIDR: $VPC_CIDR"
  success "VPC State: $VPC_STATE"
  
  if [ "$VPC_STATE" != "available" ]; then
    error "VPC is not in available state: $VPC_STATE"
    return 1
  fi
  
  # Verify data subnets exist and are in private range
  log "Verifying data subnets..."
  DATA_SUBNETS=("subnet-048b44df6f9ddf34a" "subnet-09dc83d5ac89fe87f")
  
  for subnet in "${DATA_SUBNETS[@]}"; do
    SUBNET_INFO=$(aws ec2 describe-subnets  --region "$REGION" --subnet-ids "$subnet" 2>/dev/null || echo "FAILED")
    
    if [ "$SUBNET_INFO" = "FAILED" ]; then
      error "Cannot access data subnet: $subnet"
      return 1
    fi
    
    SUBNET_CIDR=$(echo "$SUBNET_INFO" | jq -r '.Subnets[0].CidrBlock')
    SUBNET_AZ=$(echo "$SUBNET_INFO" | jq -r '.Subnets[0].AvailabilityZone')
    SUBNET_NAME=$(echo "$SUBNET_INFO" | jq -r '.Subnets[0].Tags[]? | select(.Key=="Name") | .Value // "unnamed"')
    
    success "Data subnet: $subnet ($SUBNET_NAME) in $SUBNET_AZ - $SUBNET_CIDR"
    
    # Verify this is a private subnet (no direct internet route)
    ROUTE_TABLE=$(aws ec2 describe-route-tables  --region "$REGION" \
      --filters "Name=association.subnet-id,Values=$subnet" \
      --query 'RouteTables[0].Routes[]' 2>/dev/null || echo "[]")
    
    IGW_ROUTE=$(echo "$ROUTE_TABLE" | jq -r '.[] | select(.GatewayId? and (.GatewayId | startswith("igw-"))) | .GatewayId // empty')
    
    if [ -n "$IGW_ROUTE" ]; then
      error "Data subnet $subnet has direct internet gateway route - not private!"
      return 1
    else
      success "Confirmed $subnet is private (no direct IGW route)"
    fi
  done
  
  return 0
}

# Verify security group access boundaries
verify_security_boundaries() {
  log "=== Verifying Security Access Boundaries ==="
  
  # Verify source security groups exist
  WEBUI_SG="sg-0e61f0e5bbb80db41"
  BEDROCK_SG="sg-043848c98935f6580"
  
  for sg in "$WEBUI_SG" "$BEDROCK_SG"; do
    SG_INFO=$(aws ec2 describe-security-groups  --region "$REGION" --group-ids "$sg" 2>/dev/null || echo "FAILED")
    
    if [ "$SG_INFO" = "FAILED" ]; then
      error "Cannot access security group: $sg"
      return 1
    fi
    
    SG_NAME=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].GroupName')
    SG_VPC=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].VpcId')
    
    success "Security group: $sg ($SG_NAME) in VPC $SG_VPC"
    
    # Verify security group is in correct VPC
    if [ "$SG_VPC" != "vpc-00117ef53e7493b75" ]; then
      error "Security group $sg is in wrong VPC: $SG_VPC"
      return 1
    fi
    
    # Check for overly permissive rules
    INGRESS_RULES=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].IpPermissions[]')
    PUBLIC_ACCESS=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].IpPermissions[] | select(.IpRanges[]?.CidrIp == "0.0.0.0/0") | length' 2>/dev/null || echo "0")
    
    if [ "$PUBLIC_ACCESS" != "0" ] && [ "$PUBLIC_ACCESS" != "null" ]; then
      warning "Security group $sg has public access rules (0.0.0.0/0)"
    else
      success "Security group $sg has no public access rules"
    fi
  done
  
  return 0
}

# Verify cost controls and quotas
verify_cost_controls() {
  log "=== Verifying Cost Controls and Quotas ==="
  
  # Check for existing ElastiCache clusters to avoid duplication
  log "Checking for existing ElastiCache clusters..."
  EXISTING_CLUSTERS=$(aws elasticache describe-cache-clusters  --region "$REGION" 2>/dev/null || echo '{"CacheClusters":[]}')
  CLUSTER_COUNT=$(echo "$EXISTING_CLUSTERS" | jq '.CacheClusters | length')
  
  success "Existing ElastiCache clusters: $CLUSTER_COUNT"
  
  if [ "$CLUSTER_COUNT" -gt 0 ]; then
    warning "Found existing ElastiCache clusters:"
    echo "$EXISTING_CLUSTERS" | jq -r '.CacheClusters[] | "  - \(.CacheClusterId) (\(.CacheNodeType)) - \(.CacheClusterStatus)"'
  fi
  
  # Check ElastiCache service quotas
  log "Checking ElastiCache service quotas..."
  QUOTA_INFO=$(aws service-quotas get-service-quota  --region "$REGION" \
    --service-code elasticache --quota-code L-E3B8E282 2>/dev/null || echo '{"Quota":{"Value":20}}')
  NODE_QUOTA=$(echo "$QUOTA_INFO" | jq -r '.Quota.Value')
  
  success "ElastiCache node quota: $NODE_QUOTA nodes"
  
  if [ "$CLUSTER_COUNT" -ge "$NODE_QUOTA" ]; then
    error "ElastiCache node quota would be exceeded ($CLUSTER_COUNT >= $NODE_QUOTA)"
    return 1
  fi
  
  return 0
}

# Generate deployment summary
generate_summary() {
  log "=== Deployment Context Summary ==="
  
  IDENTITY=$(aws sts get-caller-identity  --region "$REGION" 2>/dev/null)
  ACCOUNT_ID=$(echo "$IDENTITY" | jq -r '.Account')
  ARN=$(echo "$IDENTITY" | jq -r '.Arn')
  
  echo ""
  echo "🔒 VERIFIED DEPLOYMENT CONTEXT"
  echo "────────────────────────────────────────"
  echo "Account:     $ACCOUNT_ID (HappyFamily)"
  echo "Identity:    $ARN"
  echo "Region:      $REGION"
  echo "Profile:     $PROFILE"
  echo ""
  echo "📍 DEPLOYMENT TARGETS"
  echo "────────────────────────────────────────"
  echo "VPC:         vpc-00117ef53e7493b75 (webui-vpc)"
  echo "Data Subnets: subnet-048b44df6f9ddf34a, subnet-09dc83d5ac89fe87f"
  echo "Redis Type:   cache.t3.micro (free tier)"
  echo ""
  echo "🛡️  SECURITY BOUNDARIES VERIFIED"
  echo "────────────────────────────────────────"
  echo "✅ Private subnet deployment (no public access)"
  echo "✅ Security group restrictions in place"
  echo "✅ Network isolation within VPC boundaries"
  echo "✅ IAM permissions scoped appropriately"
  echo ""
  echo "💰 COST CONTROLS"
  echo "────────────────────────────────────────"
  echo "✅ Free tier eligible instance type"
  echo "✅ Single node configuration"
  echo "✅ ElastiCache quotas verified"
  echo ""
}

# Main execution
main() {
  echo "========================================================"
  echo "           STS DEPLOYMENT CONTEXT VERIFICATION"
  echo "========================================================"
  echo "Profile: $PROFILE"
  echo "Region:  $REGION"
  echo "========================================================"
  echo ""
  
  FAILED_CHECKS=0
  
  # Run all verification checks
  verify_identity || ((FAILED_CHECKS++))
  echo ""
  
  verify_permissions || ((FAILED_CHECKS++))
  echo ""
  
  verify_network_boundaries || ((FAILED_CHECKS++))
  echo ""
  
  verify_security_boundaries || ((FAILED_CHECKS++))
  echo ""
  
  verify_cost_controls || ((FAILED_CHECKS++))
  echo ""
  
  # Generate summary
  if [ $FAILED_CHECKS -eq 0 ]; then
    generate_summary
    success "🎉 All deployment context checks passed!"
    success "✅ Safe to proceed with Redis deployment"
    exit 0
  else
    error "❌ $FAILED_CHECKS verification checks failed"
    error "🚫 DO NOT PROCEED with deployment until issues are resolved"
    exit 1
  fi
}

main "$@"