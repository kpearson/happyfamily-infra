# Create LiteLLM CloudFormation Stack

## Description
Develop and deploy litellm-service-prod.yaml CloudFormation template with ECS service, task definition, IAM roles, and security groups.

Key functions:
- create_security_group(name: str, vpc_id: str, ingress_rules: List[Rule]) -> SecurityGroupId: Define network access for LiteLLM using AWS::EC2::SecurityGroup resource
- create_task_definition(image: str, cpu: int, memory: int, env_vars: Dict, secrets: List[SSMSecret]) -> TaskDefinitionArn: Configure ECS task with AWS::ECS::TaskDefinition including SSM parameter references
- configure_service_discovery(service_name: str, namespace: str, port: int) -> ServiceDiscoveryConfig: Enable DNS-based discovery using AWS::ServiceDiscovery::Service for litellm.prod.happyfamily.local

## Dependencies
- litellm-001
- litellm-002

## Acceptance Criteria

### Phase 1: Template Creation and Validation
- [ ] CloudFormation template litellm-service-prod.yaml created at cloudformation/services/litellm-service-prod.yaml
- [ ] Template passes cfn-lint validation (zero errors)
- [ ] Template passes aws cloudformation validate-template (no syntax errors)
- [ ] Template committed to git repository

### Phase 2: DEPLOYMENT TO AWS (REQUIRED - NOT JUST DOCUMENTATION)
- [ ] Deployment command executed: `aws cloudformation deploy --profile happyfamily --region us-west-2 --template-file cloudformation/services/litellm-service-prod.yaml --stack-name litellm-service-prod --capabilities CAPABILITY_IAM`
- [ ] Stack status verified: `aws cloudformation describe-stacks --profile happyfamily --region us-west-2 --stack-name litellm-service-prod` returns StackStatus=CREATE_COMPLETE or UPDATE_COMPLETE
- [ ] Stack outputs retrieved and documented

### Phase 3: Resource Verification (Proves Deployment Happened)
- [ ] Security group exists in AWS: `aws ec2 describe-security-groups --profile happyfamily --region us-west-2 --filters "Name=group-name,Values=LiteLLM-SecurityGroup-prod"` returns security group details
- [ ] IAM task execution role exists: `aws iam get-role --profile happyfamily --region us-west-2 --role-name LiteLLM-TaskExecutionRole-prod` succeeds
- [ ] IAM task execution role has SSM parameter access for /prod/litellm/* (verified via attached policy)
- [ ] IAM task role exists: `aws iam get-role --profile happyfamily --region us-west-2 --role-name LiteLLM-TaskRole-prod` succeeds
- [ ] IAM task role has AmazonBedrockFullAccess and CloudWatch Logs permissions
- [ ] Task definition created with correct specs: `aws ecs describe-task-definition --profile happyfamily --region us-west-2 --task-definition LiteLLM-TaskDefinition-prod` shows cpu=512, memory=1024, networkMode=awsvpc
- [ ] Task definition values validated (aws ecs describe-task-definition returns cpu=512, memory=1024, image=ghcr.io/berriai/litellm:v1.49.0)
- [ ] ECS service created: `aws ecs describe-services --profile happyfamily --region us-west-2 --cluster HappyFamily --services LiteLLM-prod` returns service details
- [ ] Service discovery configured: `dig +short litellm.prod.happyfamily.local` resolves to IP address (test from bastion: ssh ec2-user@16.144.41.74)
- [ ] CloudWatch log group exists: `aws logs describe-log-groups --profile happyfamily --region us-west-2 --log-group-name-prefix /ecs/LiteLLM-prod` returns log group
- [ ] Auto-scaling configured and verified: `aws application-autoscaling describe-scalable-targets --profile happyfamily --region us-west-2 --service-namespace ecs` shows min=1, max=3
- [ ] Auto-scaling policy exists: `aws application-autoscaling describe-scaling-policies --profile happyfamily --region us-west-2` shows CPU target=70%

### Deliverable
DEPLOYED AWS INFRASTRUCTURE (running CloudFormation stack with live resources), not just configuration files.

## Technical Notes
- Template location: cloudformation/services/litellm-service-prod.yaml
- Stack name: litellm-service-prod
- Deploy command: aws cloudformation deploy --template-file cloudformation/services/litellm-service-prod.yaml --stack-name litellm-service-prod --capabilities CAPABILITY_IAM
- Image: ghcr.io/berriai/litellm:v1.49.0 (pinned version, not latest)
- Container port: 4000
- Environment vars: AWS_DEFAULT_REGION, ENVIRONMENT=prod, STORE_MODEL_IN_DB=True, PORT=4000
- Secrets from SSM: DATABASE_URL, LITELLM_MASTER_KEY, LITELLM_SALT_KEY
- Command: --port 4000 --num_workers 2 (NO --config flag, database-driven config)
- Health check: wget http://localhost:4000/health/liveliness
- Launch type: EC2 (uses existing cluster capacity, $0 marginal compute cost)
