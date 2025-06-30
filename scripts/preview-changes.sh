#!/bin/bash

# Preview CloudFormation changes before deployment
# This script creates a changeset to review what will be created/modified

set -e

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
TEMPLATE_FILE="$PROJECT_ROOT/cloudformation/shared-data-infrastructure.yaml"

# Default values
ENVIRONMENT="prod"
AWS_PROFILE="happyfamily"
STACK_NAME="shared-data-prod"

echo "=================================================="
echo "Creating CloudFormation Change Set for Review"
echo "=================================================="
echo "Environment: $ENVIRONMENT"
echo "Stack Name: $STACK_NAME"
echo "AWS Profile: $AWS_PROFILE"
echo "=================================================="

# Merge parameters
SHARED_PARAMS="$PROJECT_ROOT/shared-resources/parameters/shared-prod-parameters.json"
SERVICE_PARAMS="$PROJECT_ROOT/shared-resources/parameters/shared-data-prod-service-parameters.json"
MERGED_PARAMS="/tmp/shared-data-prod-merged-parameters.json"

if [[ -f "$SERVICE_PARAMS" ]]; then
    jq -s 'add' "$SHARED_PARAMS" "$SERVICE_PARAMS" > "$MERGED_PARAMS"
else
    cp "$SHARED_PARAMS" "$MERGED_PARAMS"
fi

# Create change set
CHANGE_SET_NAME="review-$(date +%Y%m%d-%H%M%S)"

echo "Creating change set: $CHANGE_SET_NAME"

aws cloudformation create-change-set \
    --stack-name "$STACK_NAME" \
    --change-set-name "$CHANGE_SET_NAME" \
    --template-body file://"$TEMPLATE_FILE" \
    --parameters file://"$MERGED_PARAMS" \
    --capabilities CAPABILITY_NAMED_IAM \
    --profile "$AWS_PROFILE" \
    --change-set-type CREATE

# Wait for change set to be created
echo "Waiting for change set creation..."
aws cloudformation wait change-set-create-complete \
    --stack-name "$STACK_NAME" \
    --change-set-name "$CHANGE_SET_NAME" \
    --profile "$AWS_PROFILE"

# Display changes
echo ""
echo "=================================================="
echo "PROPOSED CHANGES:"
echo "=================================================="

aws cloudformation describe-change-set \
    --stack-name "$STACK_NAME" \
    --change-set-name "$CHANGE_SET_NAME" \
    --profile "$AWS_PROFILE" \
    --output json | jq '.Changes[] | {
        Action: .Type,
        ResourceType: .ResourceChange.ResourceType,
        LogicalId: .ResourceChange.LogicalResourceId,
        Replacement: .ResourceChange.Replacement
    }'

echo ""
echo "=================================================="
echo "SUMMARY:"
echo "=================================================="

# Count changes by type
echo "Resources to be created:"
aws cloudformation describe-change-set \
    --stack-name "$STACK_NAME" \
    --change-set-name "$CHANGE_SET_NAME" \
    --profile "$AWS_PROFILE" \
    --output json | jq '[.Changes[] | select(.Type == "Resource" and .ResourceChange.Action == "Add")] | length'

echo ""
echo "To execute these changes, run:"
echo "  aws cloudformation execute-change-set --change-set-name $CHANGE_SET_NAME --stack-name $STACK_NAME --profile $AWS_PROFILE"
echo ""
echo "To cancel, run:"
echo "  aws cloudformation delete-change-set --change-set-name $CHANGE_SET_NAME --stack-name $STACK_NAME --profile $AWS_PROFILE"
echo ""
echo "Or use the deployment script:"
echo "  ./scripts/deploy-service.sh shared-data prod deploy"

# Clean up
rm -f "$MERGED_PARAMS"