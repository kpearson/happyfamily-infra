# Configure CloudWatch Alarms and Alerts

## Description
Set up comprehensive CloudWatch alarms for LiteLLM, Prometheus, and Grafana with PagerDuty and Slack integration.

Key functions:
- create_service_alarm(metric_name: str, threshold: float, eval_periods: int, alarm_actions: List[str]) -> AlarmArn: Create CloudWatch alarm using PutMetricAlarm API
- configure_sns_notifications(topic_name: str, endpoints: List[Endpoint]) -> TopicArn: Set up SNS topic with PagerDuty and Slack subscriptions
- test_alarm_notification(alarm_name: str, test_state: str = "ALARM") -> NotificationResult: Trigger test alarm and verify notifications received

## Dependencies
- litellm-005
- litellm-006

## Acceptance Criteria

### Phase 1: SNS Topic Setup (EXECUTE AWS COMMANDS)
- [ ] SNS topic created for critical alarms: `aws sns create-topic --profile happyfamily --region us-west-2 --name litellm-critical-alarms`
- [ ] SNS topic created for warning alarms: `aws sns create-topic --profile happyfamily --region us-west-2 --name litellm-warning-alarms`
- [ ] PagerDuty subscription added to critical topic: `aws sns subscribe --profile happyfamily --region us-west-2` with PagerDuty endpoint
- [ ] Slack subscription added to warning topic: `aws sns subscribe --profile happyfamily --region us-west-2` with Slack webhook
- [ ] Subscriptions confirmed: `aws sns list-subscriptions-by-topic --profile happyfamily --region us-west-2` shows confirmed subscriptions

### Phase 2: CloudWatch Alarm Creation (EXECUTE AWS COMMANDS)
- [ ] Critical alarm created - Service Down: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-Service-Down ...` executed
- [ ] Critical alarm created - High Error Rate: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-High-Error-Rate ...` executed
- [ ] Critical alarm created - Database Connection Failed: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-Database-Connection-Failed ...` executed
- [ ] Warning alarm created - High CPU: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-High-CPU ...` executed
- [ ] Warning alarm created - High Memory: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-High-Memory ...` executed
- [ ] Warning alarm created - Slow Response: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name LiteLLM-Slow-Response ...` executed
- [ ] Warning alarm created - Prometheus Storage High: `aws cloudwatch put-metric-alarm --profile happyfamily --region us-west-2 --alarm-name Prometheus-Storage-High ...` executed

### Phase 3: Alarm Verification (PROVES ALARMS EXIST IN AWS)
- [ ] All 7 alarms exist: `aws cloudwatch describe-alarms --profile happyfamily --region us-west-2` shows all created alarms
- [ ] Critical alarms have SNS actions: Each critical alarm has AlarmActions pointing to critical SNS topic
- [ ] Warning alarms have SNS actions: Each warning alarm has AlarmActions pointing to warning SNS topic
- [ ] Alarm thresholds verified: describe-alarms output shows correct thresholds (UnHealthyHostCount >= 1, CPU > 80%, etc.)

### Phase 4: Testing (PROVES NOTIFICATIONS WORK)
- [ ] Test alarm triggered: `aws cloudwatch set-alarm-state --profile happyfamily --region us-west-2 --alarm-name LiteLLM-High-CPU --state-value ALARM --state-reason "Testing"` executed
- [ ] Slack notification received for test alarm (verified in Slack channel)
- [ ] PagerDuty notification tested and verified (test critical alarm, check PagerDuty)
- [ ] All alarms returned to OK state after testing

### Phase 5: Documentation
- [ ] Alarm thresholds documented in docs/runbooks/litellm-alarms.md
- [ ] Runbook includes response procedures for each alarm type
- [ ] Runbook includes commands to check alarm status and history

### Deliverable
OPERATIONAL CloudWatch alarms in AWS with verified SNS integration, not just alarm definition files or scripts.

## Technical Notes
- Critical: UnHealthyHostCount >= 1 for 2min, ErrorCount > 5% for 5min
- Warning: CPU > 80% for 5min, Memory > 80% for 5min, p95 latency > 3s for 5min
- Use SNS topics for alarm notifications
- Test with manual alarm state change or real traffic spike
