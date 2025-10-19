# Create Monitoring Services CloudFormation Stack

## Description
Develop and deploy monitoring-services-prod.yaml with Prometheus and Grafana ECS services, ALB integration, and security groups.

Key functions:
- create_efs_resources(filesystem_id: str) -> EFSResources: Define EFS filesystem, access points, and security groups in CloudFormation
- create_prometheus_task(image: str, efs_volumes: List[Volume]) -> TaskDefinition: Configure Prometheus task definition with data and config EFS mounts
- create_grafana_alb_rule(listener_arn: str, target_group_arn: str, priority: int, path_pattern: str = "/grafana*") -> ListenerRule: Add ALB routing rule for Grafana UI

## Dependencies
- litellm-003
- litellm-004

## Acceptance Criteria

### Phase 1: Template and Configuration File Creation
- [ ] CloudFormation template monitoring-services-prod.yaml created at cloudformation/services/monitoring-services-prod.yaml
- [ ] Template passes cfn-lint validation (zero errors)
- [ ] Template passes aws cloudformation validate-template (no syntax errors)
- [ ] Prometheus alert rules file created at monitoring-config/prometheus-alerts.yml
- [ ] Alert rules file validated with `promtool check rules prometheus-alerts.yml` (returns OK, 0 errors)
- [ ] Alert rules file contains required rules: HighErrorRate, SlowResponse, DatabaseDown
- [ ] Template and config files committed to git repository

### Phase 2: DEPLOYMENT TO AWS (REQUIRED - NOT JUST DOCUMENTATION)
- [ ] Deployment command executed: `aws cloudformation deploy --profile happyfamily --region us-west-2 --template-file cloudformation/services/monitoring-services-prod.yaml --stack-name monitoring-services-prod --capabilities CAPABILITY_IAM`
- [ ] Stack status verified: `aws cloudformation describe-stacks --profile happyfamily --region us-west-2 --stack-name monitoring-services-prod` returns StackStatus=CREATE_COMPLETE or UPDATE_COMPLETE
- [ ] Stack outputs retrieved and documented

### Phase 3: Resource Verification (Proves Deployment Happened)
- [ ] EFS filesystem exists: `aws efs describe-file-systems --profile happyfamily --region us-west-2 --query 'FileSystems[?Name==\`monitoring-efs-prod\`]'` returns filesystem
- [ ] EFS access points exist: `aws efs describe-access-points --profile happyfamily --region us-west-2` shows 3 access points (prometheus-data, prometheus-config, grafana-data)
- [ ] Prometheus task definition exists: `aws ecs describe-task-definition --profile happyfamily --region us-west-2 --task-definition Prometheus-TaskDefinition-prod` shows cpu=256, memory=512, networkMode=awsvpc
- [ ] Prometheus service running: `aws ecs describe-services --profile happyfamily --region us-west-2 --cluster HappyFamily --services Prometheus-prod` shows runningCount=desiredCount
- [ ] Prometheus container args verified: Task definition includes --storage.tsdb.retention.time=15d
- [ ] Prometheus service discovery configured: From bastion (ssh ec2-user@16.144.41.74): `dig +short prometheus.prod.happyfamily.local` resolves
- [ ] Grafana task definition exists: `aws ecs describe-task-definition --profile happyfamily --region us-west-2 --task-definition Grafana-TaskDefinition-prod` shows cpu=256, memory=512, networkMode=bridge
- [ ] Grafana service running: `aws ecs describe-services --profile happyfamily --region us-west-2 --cluster HappyFamily --services Grafana-prod` shows runningCount=desiredCount
- [ ] Grafana target group exists: `aws elbv2 describe-target-groups --profile happyfamily --region us-west-2 --names Grafana-TG-prod` returns target group with health check path /api/health
- [ ] ALB listener rule exists: `aws elbv2 describe-rules --profile happyfamily --region us-west-2` shows rule with priority=50 and path-pattern=/grafana*
- [ ] Security groups exist: `aws ec2 describe-security-groups --profile happyfamily --region us-west-2 --filters "Name=group-name,Values=Prometheus-SecurityGroup-prod"` and similar for Grafana and EFS
- [ ] Prometheus alert rules loaded: From bastion: `curl http://prometheus.prod.happyfamily.local:9090/api/v1/rules` shows 3+ rules

### Deliverable
DEPLOYED AWS INFRASTRUCTURE (running CloudFormation stack with Prometheus and Grafana services operational), not just configuration files.

## Technical Notes
- Template location: cloudformation/services/monitoring-services-prod.yaml
- Stack name: monitoring-services-prod
- Deploy command: aws cloudformation deploy --template-file cloudformation/services/monitoring-services-prod.yaml --stack-name monitoring-services-prod --capabilities CAPABILITY_IAM
- Prometheus image: prom/prometheus:v2.54.0 (pinned version, not latest)
- Grafana image: grafana/grafana:11.2.0 (pinned version, not latest)
- Grafana env vars: GF_SERVER_ROOT_URL=https://steadyvoice.ai/grafana, GF_SERVER_SERVE_FROM_SUB_PATH=true
- Both use EC2 launch type (existing cluster, no Fargate)
- Grafana uses existing ALB (no new ALB needed, saves ~$16/month)
- EFS transit encryption enabled for all mounts
- Prometheus alert rules file location: /prometheus-config/prometheus-alerts.yml on EFS
- Alert rules: HighErrorRate (>5% errors for 5min), SlowResponse (p95 >3s for 5min), DatabaseDown (connection failures)
