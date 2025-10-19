# Verify Infrastructure Deployment (Phase 1 Acceptance)

## Description
Run comprehensive post-deployment tests to verify all infrastructure components are operational before configuration.

Key functions:
- verify_ecs_services(cluster: str, service_names: List[str]) -> ServiceHealthStatus: Check runningCount equals desiredCount for all services using aws ecs describe-services
- verify_service_discovery(dns_names: List[str]) -> DNSResolutionStatus: Test DNS resolution for service discovery endpoints using dig or nslookup
- verify_database_tables(conn_string: str, expected_prefix: str = "litellm_") -> TableList: Query database for auto-created LiteLLM tables using SELECT table_name FROM information_schema.tables

## Dependencies
- litellm-004
- litellm-005

## Acceptance Criteria

### ECS Service Health
- [ ] All 3 ECS services running: `aws ecs describe-services --profile happyfamily --region us-west-2 --cluster HappyFamily --services LiteLLM-prod Prometheus-prod Grafana-prod` shows runningCount = desiredCount = 1 for all
- [ ] Service discovery DNS resolving (from bastion ssh ec2-user@16.144.41.74): `dig +short litellm.prod.happyfamily.local` and `dig +short prometheus.prod.happyfamily.local` return IP addresses

### Health Endpoint Testing (from bastion: ssh ec2-user@16.144.41.74)
- [ ] LiteLLM health: `curl http://litellm.prod.happyfamily.local:4000/health/liveliness` returns {"status": "healthy"}
- [ ] Prometheus health: `curl http://prometheus.prod.happyfamily.local:9090/-/healthy` returns "Prometheus is Healthy."
- [ ] Grafana health (public ALB): `curl https://steadyvoice.ai/grafana/api/health` returns {"database": "ok"}

### Database Verification (from bastion psql)
- [ ] LiteLLM database tables auto-created: `psql -h <rds-endpoint> -U litellm_user -d litellm_db -c "\dt"` shows 15-20 tables starting with litellm_

### EFS Verification
- [ ] EFS mounted and accessible from containers: `aws ecs execute-command --profile happyfamily --region us-west-2 --cluster HappyFamily --task <prometheus-task-id> --container Prometheus-container --interactive --command "ls /prometheus"`
- [ ] EFS write test completed: Create test file via Prometheus container, restart task, verify file persists

### Security Group Verification
- [ ] Security groups configured correctly: `aws ec2 describe-security-groups --profile happyfamily --region us-west-2 --filters "Name=group-name,Values=LiteLLM-SecurityGroup-prod"` shows correct ingress/egress
- [ ] Security group connectivity validated (from bastion): All health endpoint curls succeed
- [ ] Negative security test completed: From local machine (not bastion), attempt `curl http://<litellm-private-ip>:4000/health` should fail/timeout (proves private subnet isolation)

### AWS Resources Verification
- [ ] No CloudWatch alarms in ALARM state: `aws cloudwatch describe-alarms --profile happyfamily --region us-west-2 --state-value ALARM` returns empty
- [ ] All 4 SSM parameters exist and readable: `aws ssm get-parameters --profile happyfamily --region us-west-2 --names /prod/litellm/database-url /prod/litellm/master-key /prod/litellm/salt-key /prod/grafana/admin-password --with-decryption`
- [ ] CloudFormation stacks show CREATE_COMPLETE: `aws cloudformation describe-stacks --profile happyfamily --region us-west-2 --stack-name litellm-service-prod --query 'Stacks[0].StackStatus'` and similar for monitoring-services-prod

### Phase 1 Gate
- [ ] All acceptance criteria from section 10.1 (Phase 1) of deployment spec pass

## Technical Notes
- This is the Phase 1 gate - ALL criteria must pass before proceeding to Phase 2
- Run verification script or manual checklist
- Document any warnings or non-critical issues
- If any criteria fail, do NOT proceed to Phase 2 configuration
- Security group connectivity tests validate network isolation and access patterns
- EFS write test ensures data persistence across container restarts
