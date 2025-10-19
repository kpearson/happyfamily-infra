# Decommission Bedrock Gateway Service (Phase 5)

## Description
Stop Bedrock Gateway ECS service, delete CloudFormation stack, and clean up resources

## Dependencies
- litellm-017

## Acceptance Criteria
- [ ] Bedrock Gateway service desired count set to 0 (monitored for 24 hours)
- [ ] No requests to Bedrock Gateway in 24-hour verification period
- [ ] CloudFormation stack bedrock-gateway-service-prod deleted successfully (DELETE_COMPLETE)
- [ ] IAM roles BedrockGateway-TaskRole-prod and BedrockGateway-TaskExecutionRole-prod deleted
- [ ] Security group rules referencing Bedrock Gateway removed or updated
- [ ] CloudWatch log group /ecs/BedrockGateway-prod retained for audit (set retention to 30 days)
- [ ] All acceptance criteria from section 10.5 (Phase 5) pass

## Technical Notes
- First set desired count to 0 and wait 24 hours (safety window for quick restart)
- Then delete stack (irreversible)
- Retain logs for audit trail and debugging
- Cost savings: ~$10/month from Bedrock Gateway removal
