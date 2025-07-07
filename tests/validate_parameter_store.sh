#!/bin/bash

# Parameter Store Validation Test
# Tests that all expected Parameter Store values are present and accessible

set -euo pipefail

STACK_NAME="${1:-shared-data-prod}"
ENVIRONMENT="${2:-prod}"
REGION="${AWS_REGION:-us-west-2}"
PROFILE="${AWS_PROFILE:-happyfamily}"

log() {
  echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1"
}

error() {
  echo "[ERROR] $1" >&2
  exit 1
}

main() {
  log "=== Testing Parameter Store Values ==="
  log "Stack: $STACK_NAME"
  log "Environment: $ENVIRONMENT"
  log "Region: $REGION"
  log ""

  # Define expected parameters
  EXPECTED_PARAMS=(
    "/happyfamily/$ENVIRONMENT/shared-data/redis/endpoint"
    "/happyfamily/$ENVIRONMENT/shared-data/redis/port"
    "/happyfamily/$ENVIRONMENT/shared-data/timestream/database"
    "/happyfamily/$ENVIRONMENT/shared-data/timestream/table"
    "/happyfamily/$ENVIRONMENT/shared-data/timestream/region"
    "/happyfamily/$ENVIRONMENT/shared-data/cognito/user-pool-id"
    "/happyfamily/$ENVIRONMENT/shared-data/cognito/user-pool-arn"
    "/happyfamily/$ENVIRONMENT/shared-data/quotas/timestream-writes-per-hour"
    "/happyfamily/$ENVIRONMENT/shared-data/quotas/redis-max-connections"
  )

  FAILED_PARAMS=()
  SUCCESSFUL_PARAMS=()

  # Test each parameter
  for param in "${EXPECTED_PARAMS[@]}"; do
    log "Checking parameter: $param"
    
    VALUE=$(aws ssm get-parameter \
      --region "$REGION" \
      --profile "$PROFILE" \
      --name "$param" \
      --query 'Parameter.Value' \
      --output text 2>/dev/null || echo "FAILED")
    
    if [ "$VALUE" = "FAILED" ] || [ -z "$VALUE" ]; then
      log "❌ $param - MISSING or INACCESSIBLE"
      FAILED_PARAMS+=("$param")
    else
      log "✅ $param = $VALUE"
      SUCCESSFUL_PARAMS+=("$param")
    fi
  done

  log ""
  log "=== Parameter Store Test Summary ==="
  log "Total parameters tested: ${#EXPECTED_PARAMS[@]}"
  log "Successful: ${#SUCCESSFUL_PARAMS[@]}"
  log "Failed: ${#FAILED_PARAMS[@]}"

  if [ ${#FAILED_PARAMS[@]} -gt 0 ]; then
    log ""
    log "Failed parameters:"
    for param in "${FAILED_PARAMS[@]}"; do
      log "  - $param"
    done
    error "Parameter Store validation failed"
  fi

  # Test parameter path query (bulk fetch)
  log ""
  log "Testing bulk parameter fetch..."
  BULK_PARAMS=$(aws ssm get-parameters-by-path \
    --region "$REGION" \
    --profile "$PROFILE" \
    --path "/happyfamily/$ENVIRONMENT/shared-data/" \
    --recursive \
    --query 'Parameters[].Name' \
    --output text 2>/dev/null || echo "FAILED")

  if [ "$BULK_PARAMS" = "FAILED" ]; then
    log "⚠️  Bulk parameter fetch failed"
  else
    PARAM_COUNT=$(echo "$BULK_PARAMS" | wc -w)
    log "✅ Bulk fetch successful - found $PARAM_COUNT parameters"
  fi

  # Validate parameter values make sense
  log ""
  log "Validating parameter value formats..."
  
  # Check Redis endpoint format
  REDIS_ENDPOINT=$(aws ssm get-parameter \
    --region "$REGION" \
    --profile "$PROFILE" \
    --name "/happyfamily/$ENVIRONMENT/shared-data/redis/endpoint" \
    --query 'Parameter.Value' \
    --output text 2>/dev/null || echo "")
  
  if [[ "$REDIS_ENDPOINT" =~ ^[a-z0-9.-]+\.cache\.amazonaws\.com$ ]]; then
    log "✅ Redis endpoint format valid: $REDIS_ENDPOINT"
  elif [ -n "$REDIS_ENDPOINT" ]; then
    log "⚠️  Redis endpoint format unexpected: $REDIS_ENDPOINT"
  fi

  # Check Redis port
  REDIS_PORT=$(aws ssm get-parameter \
    --region "$REGION" \
    --profile "$PROFILE" \
    --name "/happyfamily/$ENVIRONMENT/shared-data/redis/port" \
    --query 'Parameter.Value' \
    --output text 2>/dev/null || echo "")
  
  if [ "$REDIS_PORT" = "6379" ]; then
    log "✅ Redis port valid: $REDIS_PORT"
  elif [ -n "$REDIS_PORT" ]; then
    log "⚠️  Redis port unexpected: $REDIS_PORT"
  fi

  # Check TimeStream database name format
  TIMESTREAM_DB=$(aws ssm get-parameter \
    --region "$REGION" \
    --profile "$PROFILE" \
    --name "/happyfamily/$ENVIRONMENT/shared-data/timestream/database" \
    --query 'Parameter.Value' \
    --output text 2>/dev/null || echo "")
  
  if [[ "$TIMESTREAM_DB" =~ ^shared-data-$ENVIRONMENT$ ]]; then
    log "✅ TimeStream database name format valid: $TIMESTREAM_DB"
  elif [ -n "$TIMESTREAM_DB" ]; then
    log "⚠️  TimeStream database name format unexpected: $TIMESTREAM_DB"
  fi

  # Check Cognito User Pool ID format
  USER_POOL_ID=$(aws ssm get-parameter \
    --region "$REGION" \
    --profile "$PROFILE" \
    --name "/happyfamily/$ENVIRONMENT/shared-data/cognito/user-pool-id" \
    --query 'Parameter.Value' \
    --output text 2>/dev/null || echo "")
  
  if [[ "$USER_POOL_ID" =~ ^us-west-2_[A-Za-z0-9]+$ ]]; then
    log "✅ Cognito User Pool ID format valid: $USER_POOL_ID"
  elif [ -n "$USER_POOL_ID" ]; then
    log "⚠️  Cognito User Pool ID format unexpected: $USER_POOL_ID"
  fi

  log ""
  log "✅ Parameter Store validation completed successfully"
}

main "$@"