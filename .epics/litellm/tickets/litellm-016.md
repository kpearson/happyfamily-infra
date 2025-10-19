# Permanent WebUI Migration - Remove Feature Flag

## Description
Update WebUI task definition to use LiteLLM permanently and remove feature flag code

## Dependencies
- litellm-015

## Acceptance Criteria
- [ ] WebUI task definition updated with OPENAI_API_BASE_URL=http://litellm.prod.happyfamily.local:4000/v1
- [ ] Feature flag code removed from WebUI codebase (no more USE_LITELLM conditional logic)
- [ ] WebUI deployed with LiteLLM as only backend (no Bedrock Gateway fallback)
- [ ] OPENAI_API_KEY updated to use virtual key from SSM (/prod/webui/litellm-api-key)
- [ ] WebUI logs show no references to feature flag (grep USE_LITELLM returns 0 results)
- [ ] WebUI successfully handles requests for 24 hours post-deployment
- [ ] Task definition verified via aws ecs describe-task-definition

## Technical Notes
- This makes LiteLLM the permanent backend
- Remove conditional logic, simplify to single API base URL
- Update environment variables in CloudFormation template
- Keep Bedrock Gateway service running for 1 more week (Phase 5)
