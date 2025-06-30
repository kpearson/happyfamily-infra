#!/bin/bash

# Blue/Green Deployment Strategy for Usage Tracking Infrastructure
# This script implements blue/green deployment by creating a new stack and switching traffic

set -euo pipefail

# Configuration
ENVIRONMENT="${1:-prod}"
ACTION="${2:-deploy}"  # deploy, switch, rollback, cleanup
REGION="${AWS_REGION:-us-west-2}"
BASE_STACK_NAME="shared-data-${ENVIRONMENT}"

# Blue/Green stack names
BLUE_STACK="${BASE_STACK_NAME}-blue"
GREEN_STACK="${BASE_STACK_NAME}-green"
ACTIVE_STACK_PARAM="/happyfamily/${ENVIRONMENT}/infrastructure/active-stack"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log() {
    echo -e "${BLUE}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" >&2
    exit 1
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

# Get currently active stack
get_active_stack() {
    aws ssm get-parameter \
        --name "$ACTIVE_STACK_PARAM" \
        --query 'Parameter.Value' \
        --output text \
        --region "$REGION" 2>/dev/null || echo "none"
}

# Get inactive stack name
get_inactive_stack() {
    local active=$(get_active_stack)
    if [[ "$active" == "$BLUE_STACK" ]]; then
        echo "$GREEN_STACK"
    else
        echo "$BLUE_STACK"
    fi
}

# Check if stack exists
stack_exists() {
    aws cloudformation describe-stacks \
        --stack-name "$1" \
        --region "$REGION" \
        >/dev/null 2>&1
}

# Wait for stack operation to complete
wait_for_stack() {
    local stack_name="$1"
    local operation="$2"
    
    log "Waiting for ${operation} to complete on ${stack_name}..."
    
    aws cloudformation wait "stack-${operation}-complete" \
        --stack-name "$stack_name" \
        --region "$REGION"
    
    local status=$(aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
        --query 'Stacks[0].StackStatus' \
        --output text \
        --region "$REGION")
    
    if [[ "$status" == *"COMPLETE" ]]; then
        success "${operation} completed successfully"
    else
        error "${operation} failed with status: ${status}"
    fi
}

# Deploy new stack (blue/green)
deploy_stack() {
    local stack_name="$1"
    local parameters_file="$2"
    
    log "Deploying stack: ${stack_name}"
    
    if stack_exists "$stack_name"; then
        warn "Stack ${stack_name} already exists. Updating..."
        aws cloudformation update-stack \
            --stack-name "$stack_name" \
            --template-body "file://cloudformation/shared-data-infrastructure.yaml" \
            --parameters "file://${parameters_file}" \
            --capabilities CAPABILITY_NAMED_IAM \
            --region "$REGION"
        wait_for_stack "$stack_name" "update"
    else
        log "Creating new stack: ${stack_name}"
        aws cloudformation create-stack \
            --stack-name "$stack_name" \
            --template-body "file://cloudformation/shared-data-infrastructure.yaml" \
            --parameters "file://${parameters_file}" \
            --capabilities CAPABILITY_NAMED_IAM \
            --tags Key=DeploymentStrategy,Value=BlueGreen \
                  Key=Environment,Value="$ENVIRONMENT" \
                  Key=Component,Value=shared-data \
            --region "$REGION"
        wait_for_stack "$stack_name" "create"
    fi
}

# Switch active stack
switch_active() {
    local new_active="$1"
    
    log "Switching active stack to: ${new_active}"
    
    # Update Parameter Store with new active stack
    aws ssm put-parameter \
        --name "$ACTIVE_STACK_PARAM" \
        --value "$new_active" \
        --type String \
        --overwrite \
        --region "$REGION"
    
    success "Active stack switched to: ${new_active}"
}

# Cleanup old stack
cleanup_stack() {
    local stack_name="$1"
    
    if stack_exists "$stack_name"; then
        log "Cleaning up stack: ${stack_name}"
        aws cloudformation delete-stack \
            --stack-name "$stack_name" \
            --region "$REGION"
        wait_for_stack "$stack_name" "delete"
        success "Stack ${stack_name} cleaned up"
    else
        warn "Stack ${stack_name} does not exist, skipping cleanup"
    fi
}

# Health check for deployed infrastructure
health_check() {
    local stack_name="$1"
    
    log "Performing health check on: ${stack_name}"
    
    # Get stack outputs
    local redis_endpoint=$(aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
        --query 'Stacks[0].Outputs[?OutputKey==`RedisEndpoint`].OutputValue' \
        --output text \
        --region "$REGION")
    
    local timestream_db=$(aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
        --query 'Stacks[0].Outputs[?OutputKey==`TimestreamDatabaseName`].OutputValue' \
        --output text \
        --region "$REGION")
    
    if [[ -n "$redis_endpoint" && -n "$timestream_db" ]]; then
        success "Health check passed - Redis: ${redis_endpoint}, TimeStream: ${timestream_db}"
        return 0
    else
        error "Health check failed - missing required outputs"
        return 1
    fi
}

# Main deployment logic
case "$ACTION" in
    "deploy")
        log "Starting blue/green deployment for environment: ${ENVIRONMENT}"
        
        # Determine which stack to deploy to
        local active=$(get_active_stack)
        local target=$(get_inactive_stack)
        
        log "Active stack: ${active}"
        log "Target stack: ${target}"
        
        # Deploy to inactive stack
        deploy_stack "$target" "shared-resources/parameters/shared-${ENVIRONMENT}-parameters.json"
        
        # Health check
        if health_check "$target"; then
            success "Deployment completed successfully. Stack ready for switch."
            echo "Run: $0 $ENVIRONMENT switch"
        else
            error "Health check failed. Not switching active stack."
        fi
        ;;
        
    "switch")
        local active=$(get_active_stack)
        local target=$(get_inactive_stack)
        
        if ! stack_exists "$target"; then
            error "Target stack ${target} does not exist. Deploy first."
        fi
        
        if health_check "$target"; then
            switch_active "$target"
            success "Traffic switched to: ${target}"
            echo "Previous stack ${active} is now standby. Run cleanup when ready."
        else
            error "Health check failed. Not switching."
        fi
        ;;
        
    "rollback")
        local active=$(get_active_stack)
        local previous=$(get_inactive_stack)
        
        if ! stack_exists "$previous"; then
            error "Previous stack ${previous} does not exist. Cannot rollback."
        fi
        
        warn "Rolling back from ${active} to ${previous}"
        if health_check "$previous"; then
            switch_active "$previous"
            success "Rollback completed. Active stack: ${previous}"
        else
            error "Rollback target failed health check."
        fi
        ;;
        
    "cleanup")
        local active=$(get_active_stack)
        local inactive=$(get_inactive_stack)
        
        if [[ "$active" == "none" ]]; then
            error "No active stack found. Cannot determine which stack to cleanup."
        fi
        
        warn "This will delete the inactive stack: ${inactive}"
        read -p "Are you sure? (yes/no): " -r
        if [[ $REPLY == "yes" ]]; then
            cleanup_stack "$inactive"
        else
            log "Cleanup cancelled"
        fi
        ;;
        
    "status")
        local active=$(get_active_stack)
        log "Environment: ${ENVIRONMENT}"
        log "Active Stack: ${active}"
        
        if stack_exists "$BLUE_STACK"; then
            log "Blue Stack: EXISTS"
        else
            log "Blue Stack: NOT EXISTS"
        fi
        
        if stack_exists "$GREEN_STACK"; then
            log "Green Stack: EXISTS"
        else
            log "Green Stack: NOT EXISTS"
        fi
        ;;
        
    *)
        echo "Usage: $0 <environment> <action>"
        echo "Actions:"
        echo "  deploy   - Deploy to inactive stack"
        echo "  switch   - Switch traffic to new stack"
        echo "  rollback - Rollback to previous stack"
        echo "  cleanup  - Delete inactive stack"
        echo "  status   - Show current deployment status"
        exit 1
        ;;
esac