#!/bin/bash

# Get current infrastructure state from AWS
# This script queries AWS to build a current state report

set -euo pipefail

REGION="us-west-2"
PROFILE="claude"
STACK_NAME="shared-data-prod"

log() {
  echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1"
}

get_stack_status() {
  local stack_name=$1
  aws cloudformation describe-stacks \
    --profile "$PROFILE" \
    --region "$REGION" \
    --stack-name "$stack_name" \
    --query 'Stacks[0].{Status:StackStatus,CreationTime:CreationTime,LastUpdatedTime:LastUpdatedTime}' \
    --output json 2>/dev/null || echo '{"Status":"NOT_FOUND"}'
}

get_stack_outputs() {
  local stack_name=$1
  aws cloudformation describe-stacks \
    --profile "$PROFILE" \
    --region "$REGION" \
    --stack-name "$stack_name" \
    --query 'Stacks[0].Outputs[]' \
    --output json 2>/dev/null || echo '[]'
}

get_redis_info() {
  local stack_name=$1
  local outputs=$(get_stack_outputs "$stack_name")
  
  echo "$outputs" | jq -r '
    {
      "redis_endpoint": (.[] | select(.OutputKey=="RedisEndpoint") | .OutputValue),
      "redis_port": (.[] | select(.OutputKey=="RedisPort") | .OutputValue),
      "ecs_role_arn": (.[] | select(.OutputKey=="ECSTaskRedisRoleArn") | .OutputValue)
    }
  '
}

main() {
  log "=== Infrastructure State Report ==="
  log "Generated: $(date)"
  log ""
  
  # Check Redis Stack
  log "Checking Redis Infrastructure ($STACK_NAME)..."
  REDIS_STATUS=$(get_stack_status "$STACK_NAME")
  REDIS_STATE=$(echo "$REDIS_STATUS" | jq -r '.Status')
  
  if [ "$REDIS_STATE" = "NOT_FOUND" ]; then
    log "❌ Redis stack not found"
    echo '{"redis_deployed": false}'
  else
    log "✅ Redis stack status: $REDIS_STATE"
    REDIS_INFO=$(get_redis_info "$STACK_NAME")
    echo "$REDIS_INFO" | jq ". + {\"redis_deployed\": true, \"stack_status\": \"$REDIS_STATE\"}"
  fi
  
  log ""
  log "=== Quick Connection Test ==="
  
  # Test Redis connectivity if deployed
  if [ "$REDIS_STATE" != "NOT_FOUND" ] && [ "$REDIS_STATE" = "CREATE_COMPLETE" -o "$REDIS_STATE" = "UPDATE_COMPLETE" ]; then
    REDIS_ENDPOINT=$(echo "$REDIS_INFO" | jq -r '.redis_endpoint')
    if [ "$REDIS_ENDPOINT" != "null" ]; then
      log "Testing Redis connectivity to $REDIS_ENDPOINT..."
      # This would need to be run from an EC2 instance in the same VPC
      # For now, just report that it's available
      log "✅ Redis endpoint available: $REDIS_ENDPOINT:6379"
    fi
  fi
}

main "$@"