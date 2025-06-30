#!/bin/bash

# Multi-Service Deployment Script
# Deploys individual services or all services in dependency order

set -euo pipefail

# Configuration
SERVICE="${1:-}"
ENVIRONMENT="${2:-prod}"
ACTION="${3:-deploy}"  # deploy, delete, status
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

# Service definitions with dependencies
declare -A SERVICES=(
    ["shared-infrastructure"]="cloudformation/shared-infrastructure.yaml"
    ["shared-data"]="cloudformation/shared-data-infrastructure.yaml"
    # Future services can be added here as they are implemented:
    # ["cognito"]="cloudformation/cognito-infrastructure.yaml"
    # ["api-gateway"]="cloudformation/api-gateway-infrastructure.yaml"  
    # ["monitoring"]="cloudformation/monitoring-infrastructure.yaml"
)

# Service deployment order (dependencies)
SERVICE_ORDER=(
    "shared-infrastructure"  # Optional: Shared monitoring and parameter store
    "shared-data"           # Core service: TimeStream and Redis for analytics, caching, rate limiting
    # Future services will be added here as they are implemented
)

# Check if service exists
service_exists() {
    local service="$1"
    [[ -n "${SERVICES[$service]:-}" ]]
}

# Merge shared and service-specific parameter files
merge_parameter_files() {
    local service="$1"
    local environment="$2"
    
    local shared_params="shared-resources/parameters/shared-${environment}-parameters.json"
    local service_params="shared-resources/parameters/${service}-${environment}-service-parameters.json"
    local merged_params="/tmp/${service}-${environment}-merged-parameters.json"
    
    # Check if shared parameters exist
    if [[ ! -f "$shared_params" ]]; then
        error "Shared parameters file not found: ${shared_params}"
    fi
    
    # Check if service parameters exist (optional)
    if [[ -f "$service_params" ]]; then
        log "Merging shared and service parameters"
        jq -s 'add' "$shared_params" "$service_params" > "$merged_params"
    else
        warn "Service parameters file not found: ${service_params}"
        log "Using only shared parameters"
        cp "$shared_params" "$merged_params"
    fi
    
    echo "$merged_params"
}

# Check if stack exists
stack_exists() {
    local stack_name="$1"
    aws cloudformation describe-stacks \
        --stack-name "$stack_name" \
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
        return 0
    else
        error "${operation} failed with status: ${status}"
        return 1
    fi
}

# Deploy a single service
deploy_service() {
    local service="$1"
    local environment="$2"
    
    if ! service_exists "$service"; then
        error "Service '$service' not found. Available services: ${!SERVICES[@]}"
    fi
    
    local template_file="${SERVICES[$service]}"
    local parameter_file=$(merge_parameter_files "$service" "$environment")
    local stack_name="${service}-${environment}"
    
    log "Deploying service: ${service} (${environment})"
    log "Template: ${template_file}"
    log "Parameters: ${parameter_file}"
    
    # Check if template file exists
    if [[ ! -f "$template_file" ]]; then
        error "Template file not found: ${template_file}"
    fi
    
    if stack_exists "$stack_name"; then
        warn "Stack ${stack_name} already exists. Updating..."
        aws cloudformation update-stack \
            --stack-name "$stack_name" \
            --template-body "file://${template_file}" \
            --parameters "file://${parameter_file}" \
            --capabilities CAPABILITY_NAMED_IAM \
            --region "$REGION" || {
                local exit_code=$?
                if [[ $exit_code -eq 255 ]]; then
                    warn "No updates to perform for ${stack_name}"
                    return 0
                else
                    error "Failed to update stack ${stack_name}"
                fi
            }
        wait_for_stack "$stack_name" "update"
    else
        log "Creating new stack: ${stack_name}"
        aws cloudformation create-stack \
            --stack-name "$stack_name" \
            --template-body "file://${template_file}" \
            --parameters "file://${parameter_file}" \
            --capabilities CAPABILITY_NAMED_IAM \
            --tags Key=Environment,Value="$environment" \
                  Key=Service,Value="$service" \
                  Key=ManagedBy,Value=script \
            --region "$REGION"
        wait_for_stack "$stack_name" "create"
    fi
    
    success "Service ${service} deployed successfully"
    
    # Clean up temporary parameter file
    rm -f "$parameter_file"
}

# Delete a service
delete_service() {
    local service="$1"
    local environment="$2"
    local stack_name="${service}-${environment}"
    
    if ! stack_exists "$stack_name"; then
        warn "Stack ${stack_name} does not exist"
        return 0
    fi
    
    warn "Deleting service: ${service} (${environment})"
    read -p "Are you sure you want to delete ${stack_name}? (yes/no): " -r
    if [[ $REPLY == "yes" ]]; then
        aws cloudformation delete-stack \
            --stack-name "$stack_name" \
            --region "$REGION"
        wait_for_stack "$stack_name" "delete"
        success "Service ${service} deleted successfully"
    else
        log "Deletion cancelled"
    fi
}

# Show service status
show_service_status() {
    local service="$1"
    local environment="$2"
    local stack_name="${service}-${environment}"
    
    if stack_exists "$stack_name"; then
        local status=$(aws cloudformation describe-stacks \
            --stack-name "$stack_name" \
            --query 'Stacks[0].StackStatus' \
            --output text \
            --region "$REGION")
        
        local creation_time=$(aws cloudformation describe-stacks \
            --stack-name "$stack_name" \
            --query 'Stacks[0].CreationTime' \
            --output text \
            --region "$REGION")
        
        echo "  ${service}: ${status} (Created: ${creation_time})"
    else
        echo "  ${service}: NOT_DEPLOYED"
    fi
}

# Deploy all services in order
deploy_all_services() {
    local environment="$1"
    
    log "Deploying all services in dependency order for environment: ${environment}"
    
    for service in "${SERVICE_ORDER[@]}"; do
        if service_exists "$service"; then
            deploy_service "$service" "$environment"
        else
            warn "Service ${service} template not found, skipping..."
        fi
    done
    
    success "All services deployed successfully"
}

# Show status of all services
show_all_status() {
    local environment="$1"
    
    log "Service status for environment: ${environment}"
    
    for service in "${SERVICE_ORDER[@]}"; do
        if service_exists "$service"; then
            show_service_status "$service" "$environment"
        fi
    done
}

# Validate dependencies
validate_dependencies() {
    local service="$1"
    local environment="$2"
    
    case "$service" in
        "shared-data")
            # No dependencies - shared-data is a core service
            ;;
        "shared-infrastructure")
            # No dependencies - provides shared monitoring and parameters
            ;;
        # Future service dependencies will be added here
        # "cognito")
        #     # No dependencies - import existing Cognito resources
        #     ;;
        # "api-gateway")
        #     local shared_data_stack="shared-data-${environment}"
        #     if ! stack_exists "$shared_data_stack"; then
        #         error "Dependency not met: ${shared_data_stack} must be deployed before api-gateway"
        #     fi
        #     ;;
    esac
}

# Main execution
case "$ACTION" in
    "deploy")
        if [[ "$SERVICE" == "all" ]]; then
            deploy_all_services "$ENVIRONMENT"
        elif [[ -n "$SERVICE" ]]; then
            validate_dependencies "$SERVICE" "$ENVIRONMENT"
            deploy_service "$SERVICE" "$ENVIRONMENT"
        else
            error "Service name required. Use 'all' to deploy all services or specify: ${!SERVICES[@]}"
        fi
        ;;
        
    "delete")
        if [[ "$SERVICE" == "all" ]]; then
            # Delete in reverse order
            for ((i=${#SERVICE_ORDER[@]}-1; i>=0; i--)); do
                service="${SERVICE_ORDER[i]}"
                if service_exists "$service"; then
                    delete_service "$service" "$ENVIRONMENT"
                fi
            done
        elif [[ -n "$SERVICE" ]]; then
            delete_service "$SERVICE" "$ENVIRONMENT"
        else
            error "Service name required. Use 'all' to delete all services or specify: ${!SERVICES[@]}"
        fi
        ;;
        
    "status")
        if [[ "$SERVICE" == "all" || -z "$SERVICE" ]]; then
            show_all_status "$ENVIRONMENT"
        else
            show_service_status "$SERVICE" "$ENVIRONMENT"
        fi
        ;;
        
    *)
        echo "Usage: $0 <service|all> [environment] [action]"
        echo ""
        echo "Services: ${!SERVICES[@]} all"
        echo "Environments: staging prod"
        echo "Actions: deploy delete status"
        echo ""
        echo "Examples:"
        echo "  $0 shared-data prod deploy      # Deploy shared data to production"
        echo "  $0 all prod deploy              # Deploy all services to production"
        echo "  $0 all staging status           # Show status of all staging services (when implemented)"
        echo "  $0 shared-data staging delete   # Delete shared data from staging (when implemented)"
        echo ""
        echo "Service deployment order:"
        for service in "${SERVICE_ORDER[@]}"; do
            echo "  ${service}"
        done
        exit 1
        ;;
esac