#!/bin/bash

# Redis Connectivity Test via SSM
# Tests Redis connectivity from within the VPC using SSM

set -euo pipefail

STACK_NAME="${1:-shared-data-prod}"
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
  log "=== Testing Redis Connectivity via SSM ==="
  
  # Get Redis endpoint from stack outputs
  log "Getting Redis endpoint from CloudFormation stack: $STACK_NAME"
  REDIS_ENDPOINT=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --profile "$PROFILE" \
    --query 'Stacks[0].Outputs[?OutputKey==`RedisEndpoint`].OutputValue' \
    --output text 2>/dev/null)

  if [ -z "$REDIS_ENDPOINT" ] || [ "$REDIS_ENDPOINT" = "None" ]; then
    error "Could not retrieve Redis endpoint from stack $STACK_NAME"
  fi

  log "Redis endpoint: $REDIS_ENDPOINT"

  # Find an instance in the VPC to run commands on
  log "Finding suitable instance in VPC for testing"
  INSTANCE_ID=$(aws ec2 describe-instances \
    --region "$REGION" \
    --profile "$PROFILE" \
    --filters "Name=instance-state-name,Values=running" \
              "Name=vpc-id,Values=vpc-00117ef53e7493b75" \
    --query 'Reservations[0].Instances[0].InstanceId' \
    --output text 2>/dev/null)

  if [ "$INSTANCE_ID" = "None" ] || [ -z "$INSTANCE_ID" ]; then
    log "⚠️  No running instances found in VPC. Skipping Redis connectivity test."
    exit 0
  fi

  log "Testing from instance: $INSTANCE_ID"

  # Check SSM connectivity first
  SSM_STATUS=$(aws ssm describe-instance-information \
    --region "$REGION" \
    --profile "$PROFILE" \
    --filters "Key=InstanceIds,Values=$INSTANCE_ID" \
    --query 'InstanceInformationList[0].PingStatus' \
    --output text 2>/dev/null || echo "Unknown")

  if [ "$SSM_STATUS" != "Online" ]; then
    log "⚠️  Instance $INSTANCE_ID not available via SSM (Status: $SSM_STATUS). Skipping test."
    exit 0
  fi

  # Test Redis connectivity via SSM
  log "Sending Redis connectivity test command via SSM"
  COMMAND_ID=$(aws ssm send-command \
    --region "$REGION" \
    --profile "$PROFILE" \
    --instance-ids "$INSTANCE_ID" \
    --document-name "AWS-RunShellScript" \
    --parameters "commands=[
      'echo \"=== Redis Connectivity Test ===\"',
      'echo \"Testing connection to: $REDIS_ENDPOINT\"',
      'echo \"Installing redis-tools if needed...\"',
      'which redis-cli || (yum install -y redis-tools 2>/dev/null || apt-get update && apt-get install -y redis-tools 2>/dev/null || echo \"Could not install redis-tools\")',
      'echo \"Testing Redis PING...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 ping 2>&1 || echo \"PING failed\"',
      'echo \"Testing Redis INFO...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 info server 2>&1 | head -5 || echo \"INFO failed\"',
      'echo \"Testing basic SET/GET...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 set test:connectivity \"$(date)\" 2>&1 || echo \"SET failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 get test:connectivity 2>&1 || echo \"GET failed\"',
      'echo \"Testing TTL operations for usage tracking...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 set test:usage:daily 100 EX 86400 2>&1 || echo \"SET with TTL failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 ttl test:usage:daily 2>&1 || echo \"TTL check failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 expire test:connectivity 60 2>&1 || echo \"EXPIRE failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 persist test:connectivity 2>&1 || echo \"PERSIST failed\"',
      'echo \"Testing INCR operations for counters...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 incr test:counter 2>&1 || echo \"INCR failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 incrby test:counter 5 2>&1 || echo \"INCRBY failed\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 get test:counter 2>&1 || echo \"GET counter failed\"',
      'echo \"Cleaning up test keys...\"',
      'timeout 10 redis-cli -h $REDIS_ENDPOINT -p 6379 del test:connectivity test:usage:daily test:counter 2>&1 || echo \"Cleanup failed\"',
      'echo \"=== Redis Test Complete ===\"'
    ]" \
    --query 'Command.CommandId' \
    --output text)

  if [ -z "$COMMAND_ID" ]; then
    error "Failed to send SSM command"
  fi

  log "Command ID: $COMMAND_ID"
  log "Waiting for SSM command to complete..."

  # Wait for command completion (timeout after 5 minutes)
  aws ssm wait command-executed \
    --region "$REGION" \
    --profile "$PROFILE" \
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --cli-read-timeout 300 \
    --cli-connect-timeout 60

  # Get command results
  log "=== Redis Test Results ==="
  STDOUT=$(aws ssm get-command-invocation \
    --region "$REGION" \
    --profile "$PROFILE" \
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --query 'StandardOutputContent' \
    --output text)

  STDERR=$(aws ssm get-command-invocation \
    --region "$REGION" \
    --profile "$PROFILE" \
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --query 'StandardErrorContent' \
    --output text)

  echo "$STDOUT"
  
  if [ -n "$STDERR" ] && [ "$STDERR" != "None" ]; then
    log "Standard Error Output:"
    echo "$STDERR"
  fi

  # Check if command succeeded
  STATUS=$(aws ssm get-command-invocation \
    --region "$REGION" \
    --profile "$PROFILE" \
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --query 'Status' \
    --output text)

  if [ "$STATUS" = "Success" ]; then
    # Additional check: ensure PING was successful
    if echo "$STDOUT" | grep -q "PONG"; then
      log "✅ Redis connectivity test passed"
      exit 0
    else
      log "❌ Redis connectivity test failed - no PONG response"
      exit 1
    fi
  else
    log "❌ Redis connectivity test failed with status: $STATUS"
    exit 1
  fi
}

main "$@"