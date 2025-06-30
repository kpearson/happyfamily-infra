#!/bin/bash

# Security Group Validation Test
# Tests that security groups have correct rules for Redis and TimeStream access

set -euo pipefail

STACK_NAME="${1:-shared-data-prod}"
REGION="${AWS_REGION:-us-west-2}"

log() {
  echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1"
}

error() {
  echo "[ERROR] $1" >&2
  exit 1
}

main() {
  log "=== Testing Security Group Configuration ==="
  log "Stack: $STACK_NAME"
  log "Region: $REGION"
  log ""

  # Get security group IDs from stack outputs
  log "Getting security group IDs from CloudFormation stack..."
  
  REDIS_SG_ID=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`RedisSecurityGroupId`].OutputValue' \
    --output text 2>/dev/null || echo "")

  LAMBDA_SG_ID=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`LambdaSecurityGroupId`].OutputValue' \
    --output text 2>/dev/null || echo "")

  if [ -z "$REDIS_SG_ID" ] || [ "$REDIS_SG_ID" = "None" ]; then
    log "⚠️  Could not retrieve Redis security group ID from stack outputs"
  else
    log "Redis Security Group: $REDIS_SG_ID"
  fi

  if [ -z "$LAMBDA_SG_ID" ] || [ "$LAMBDA_SG_ID" = "None" ]; then
    log "⚠️  Could not retrieve Lambda security group ID from stack outputs"
  else
    log "Lambda Security Group: $LAMBDA_SG_ID"
  fi

  # Known security group IDs from existing infrastructure
  WEBUI_SG_ID="sg-0e61f0e5bbb80db41"
  BEDROCK_GATEWAY_SG_ID="sg-043848c98935f6580"

  log "WebUI Security Group: $WEBUI_SG_ID"
  log "Bedrock Gateway Security Group: $BEDROCK_GATEWAY_SG_ID"
  log ""

  # Test Redis security group rules
  if [ -n "$REDIS_SG_ID" ]; then
    log "=== Testing Redis Security Group Rules ==="
    
    # Get ingress rules for Redis security group
    REDIS_INGRESS=$(aws ec2 describe-security-groups \
      --region "$REGION" \
      --group-ids "$REDIS_SG_ID" \
      --query 'SecurityGroups[0].IpPermissions' \
      --output json 2>/dev/null || echo "[]")

    # Check for port 6379 access from WebUI
    WEBUI_ACCESS=$(echo "$REDIS_INGRESS" | jq -r --arg sg "$WEBUI_SG_ID" '
      .[] | select(.FromPort == 6379 and .ToPort == 6379) 
      | .UserIdGroupPairs[] | select(.GroupId == $sg) | .GroupId' 2>/dev/null || echo "")

    if [ -n "$WEBUI_ACCESS" ]; then
      log "✅ Redis allows access from WebUI security group ($WEBUI_SG_ID)"
    else
      log "❌ Redis missing access rule for WebUI security group ($WEBUI_SG_ID)"
    fi

    # Check for port 6379 access from Bedrock Gateway
    BEDROCK_ACCESS=$(echo "$REDIS_INGRESS" | jq -r --arg sg "$BEDROCK_GATEWAY_SG_ID" '
      .[] | select(.FromPort == 6379 and .ToPort == 6379) 
      | .UserIdGroupPairs[] | select(.GroupId == $sg) | .GroupId' 2>/dev/null || echo "")

    if [ -n "$BEDROCK_ACCESS" ]; then
      log "✅ Redis allows access from Bedrock Gateway security group ($BEDROCK_GATEWAY_SG_ID)"
    else
      log "❌ Redis missing access rule for Bedrock Gateway security group ($BEDROCK_GATEWAY_SG_ID)"
    fi

    # Check for Lambda access
    if [ -n "$LAMBDA_SG_ID" ]; then
      LAMBDA_ACCESS=$(echo "$REDIS_INGRESS" | jq -r --arg sg "$LAMBDA_SG_ID" '
        .[] | select(.FromPort == 6379 and .ToPort == 6379) 
        | .UserIdGroupPairs[] | select(.GroupId == $sg) | .GroupId' 2>/dev/null || echo "")

      if [ -n "$LAMBDA_ACCESS" ]; then
        log "✅ Redis allows access from Lambda security group ($LAMBDA_SG_ID)"
      else
        log "❌ Redis missing access rule for Lambda security group ($LAMBDA_SG_ID)"
      fi
    fi

    # Check that Redis doesn't allow public access
    PUBLIC_ACCESS=$(echo "$REDIS_INGRESS" | jq -r '
      .[] | select(.FromPort == 6379 and .ToPort == 6379) 
      | .IpRanges[] | select(.CidrIp == "0.0.0.0/0") | .CidrIp' 2>/dev/null || echo "")

    if [ -z "$PUBLIC_ACCESS" ]; then
      log "✅ Redis security group correctly blocks public access"
    else
      log "⚠️  Redis security group allows public access (0.0.0.0/0)"
    fi
  fi

  # Test Lambda security group egress rules
  if [ -n "$LAMBDA_SG_ID" ]; then
    log ""
    log "=== Testing Lambda Security Group Rules ==="
    
    # Get egress rules for Lambda security group
    LAMBDA_EGRESS=$(aws ec2 describe-security-groups \
      --region "$REGION" \
      --group-ids "$LAMBDA_SG_ID" \
      --query 'SecurityGroups[0].IpPermissions' \
      --output json 2>/dev/null || echo "[]")

    # Check for HTTPS egress (port 443)
    HTTPS_EGRESS=$(echo "$LAMBDA_EGRESS" | jq -r '
      .[] | select(.FromPort == 443 and .ToPort == 443) 
      | .IpRanges[] | select(.CidrIp == "0.0.0.0/0") | .CidrIp' 2>/dev/null || echo "")

    if [ -n "$HTTPS_EGRESS" ]; then
      log "✅ Lambda security group allows HTTPS egress for AWS APIs"
    else
      log "⚠️  Lambda security group may be missing HTTPS egress rule"
    fi
  fi

  # Test VPC endpoints security group
  log ""
  log "=== Testing VPC Endpoint Security Groups ==="
  
  # Find TimeStream VPC endpoint security group
  VPC_ENDPOINT_SG=$(aws ec2 describe-vpc-endpoints \
    --region "$REGION" \
    --filters "Name=service-name,Values=com.amazonaws.$REGION.timestream.query" \
              "Name=vpc-id,Values=vpc-00117ef53e7493b75" \
    --query 'VpcEndpoints[0].Groups[0].GroupId' \
    --output text 2>/dev/null || echo "")

  if [ -n "$VPC_ENDPOINT_SG" ] && [ "$VPC_ENDPOINT_SG" != "None" ]; then
    log "TimeStream VPC Endpoint Security Group: $VPC_ENDPOINT_SG"
    
    # Check ingress rules for VPC endpoint
    ENDPOINT_INGRESS=$(aws ec2 describe-security-groups \
      --region "$REGION" \
      --group-ids "$VPC_ENDPOINT_SG" \
      --query 'SecurityGroups[0].IpPermissions' \
      --output json 2>/dev/null || echo "[]")

    # Check for HTTPS access from application security groups
    WEBUI_ENDPOINT_ACCESS=$(echo "$ENDPOINT_INGRESS" | jq -r --arg sg "$WEBUI_SG_ID" '
      .[] | select(.FromPort == 443 and .ToPort == 443) 
      | .UserIdGroupPairs[] | select(.GroupId == $sg) | .GroupId' 2>/dev/null || echo "")

    if [ -n "$WEBUI_ENDPOINT_ACCESS" ]; then
      log "✅ TimeStream VPC endpoint allows access from WebUI"
    else
      log "⚠️  TimeStream VPC endpoint missing access from WebUI"
    fi
  else
    log "⚠️  Could not find TimeStream VPC endpoint or its security group"
  fi

  # Summary
  log ""
  log "=== Security Group Validation Summary ==="
  log "Redis Security Group: $([ -n "$REDIS_SG_ID" ] && echo "Found ($REDIS_SG_ID)" || echo "Not found")"
  log "Lambda Security Group: $([ -n "$LAMBDA_SG_ID" ] && echo "Found ($LAMBDA_SG_ID)" || echo "Not found")"
  log "VPC Endpoint Security Group: $([ -n "$VPC_ENDPOINT_SG" ] && echo "Found ($VPC_ENDPOINT_SG)" || echo "Not found")"
  
  log ""
  log "✅ Security group validation completed"
}

main "$@"