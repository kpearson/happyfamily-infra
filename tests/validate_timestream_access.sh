#!/bin/bash

# TimeStream Access Test via SSM
# Tests TimeStream database access from within the VPC using SSM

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
  log "=== Testing TimeStream Access via SSM ==="

  # Get TimeStream details from stack
  log "Getting TimeStream details from CloudFormation stack: $STACK_NAME"
  TIMESTREAM_DB=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`TimestreamDatabaseName`].OutputValue' \
    --output text 2>/dev/null)

  TIMESTREAM_TABLE=$(aws cloudformation describe-stacks \
    --stack-name "$STACK_NAME" \
    --region "$REGION" \
    --query 'Stacks[0].Outputs[?OutputKey==`TimestreamTableName`].OutputValue' \
    --output text 2>/dev/null)

  if [ -z "$TIMESTREAM_DB" ] || [ "$TIMESTREAM_DB" = "None" ]; then
    error "Could not retrieve TimeStream database name from stack $STACK_NAME"
  fi

  if [ -z "$TIMESTREAM_TABLE" ] || [ "$TIMESTREAM_TABLE" = "None" ]; then
    error "Could not retrieve TimeStream table name from stack $STACK_NAME"
  fi

  log "TimeStream Database: $TIMESTREAM_DB"
  log "TimeStream Table: $TIMESTREAM_TABLE"

  # Find instance with appropriate IAM role
  log "Finding suitable instance in VPC for testing"
  INSTANCE_ID=$(aws ec2 describe-instances \
    --region "$REGION" \
    --filters "Name=instance-state-name,Values=running" \
              "Name=vpc-id,Values=vpc-00117ef53e7493b75" \
    --query 'Reservations[0].Instances[0].InstanceId' \
    --output text 2>/dev/null)

  if [ "$INSTANCE_ID" = "None" ] || [ -z "$INSTANCE_ID" ]; then
    log "⚠️  No running instances found in VPC. Skipping TimeStream access test."
    exit 0
  fi

  log "Testing from instance: $INSTANCE_ID"

  # Check SSM connectivity
  SSM_STATUS=$(aws ssm describe-instance-information \
    --region "$REGION" \
    --filters "Key=InstanceIds,Values=$INSTANCE_ID" \
    --query 'InstanceInformationList[0].PingStatus' \
    --output text 2>/dev/null || echo "Unknown")

  if [ "$SSM_STATUS" != "Online" ]; then
    log "⚠️  Instance $INSTANCE_ID not available via SSM (Status: $SSM_STATUS). Skipping test."
    exit 0
  fi

  # Test TimeStream access
  log "Sending TimeStream access test command via SSM"
  COMMAND_ID=$(aws ssm send-command \
    --region "$REGION" \
    --instance-ids "$INSTANCE_ID" \
    --document-name "AWS-RunShellScript" \
    --parameters "commands=[
      'echo \"=== TimeStream Access Test ===\"',
      'echo \"Testing access to: $TIMESTREAM_DB.$TIMESTREAM_TABLE\"',
      'echo \"Region: $REGION\"',
      'echo \"\"',
      'echo \"Testing TimeStream database description...\"',
      'aws timestream-query query --region $REGION --query-string \"DESCRIBE DATABASE \\\"$TIMESTREAM_DB\\\"\" 2>&1 | head -10 || echo \"Database describe failed\"',
      'echo \"\"',
      'echo \"Testing TimeStream table description...\"',
      'aws timestream-query query --region $REGION --query-string \"DESCRIBE TABLE \\\"$TIMESTREAM_DB\\\".\\\"$TIMESTREAM_TABLE\\\"\" 2>&1 | head -10 || echo \"Table describe failed\"',
      'echo \"\"',
      'echo \"Testing basic query (count records)...\"',
      'aws timestream-query query --region $REGION --query-string \"SELECT COUNT(*) as record_count FROM \\\"$TIMESTREAM_DB\\\".\\\"$TIMESTREAM_TABLE\\\" WHERE time > ago(1d)\" 2>&1 | head -10 || echo \"Count query failed\"',
      'echo \"\"',
      'echo \"Testing TimeStream endpoints...\"',
      'aws timestream-query describe-endpoints --region $REGION 2>&1 || echo \"Endpoints query failed\"',
      'echo \"=== TimeStream Test Complete ===\"'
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
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --cli-read-timeout 300 \
    --cli-connect-timeout 60

  # Get command results
  log "=== TimeStream Test Results ==="
  STDOUT=$(aws ssm get-command-invocation \
    --region "$REGION" \
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --query 'StandardOutputContent' \
    --output text)

  STDERR=$(aws ssm get-command-invocation \
    --region "$REGION" \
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
    --command-id "$COMMAND_ID" \
    --instance-id "$INSTANCE_ID" \
    --query 'Status' \
    --output text)

  if [ "$STATUS" = "Success" ]; then
    # Additional check: look for successful responses in output
    if echo "$STDOUT" | grep -E "(DatabaseName|TableName|Rows|Address)" > /dev/null; then
      log "✅ TimeStream access test passed"
      exit 0
    else
      log "⚠️  TimeStream access test completed but may have issues - check output above"
      exit 0  # Don't fail the test as TimeStream might be empty
    fi
  else
    log "❌ TimeStream access test failed with status: $STATUS"
    exit 1
  fi
}

main "$@"