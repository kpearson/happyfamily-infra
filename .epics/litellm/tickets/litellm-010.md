# Implement WebUI Feature Flag for Canary Deployment

## Description
Add USE_LITELLM feature flag to WebUI code to enable gradual traffic migration from Bedrock Gateway to LiteLLM.

Key functions:
- implement_feature_flag(env_var: str = "USE_LITELLM", default: bool = False) -> FeatureFlagConfig: Add conditional routing logic in WebUI code to switch between LiteLLM and Bedrock Gateway
- create_ssm_flag(param_name: str, initial_value: str = "false") -> None: Create SSM parameter /prod/webui/use-litellm for runtime control
- test_rollback(flag_values: List[bool], expected_backends: List[str]) -> RollbackValidation: Verify instant traffic switch by toggling flag between true/false
- get_canary_users(ssm_param: str = "/prod/webui/litellm-canary-users") -> List[str]: Read comma-separated user IDs from SSM parameter for per-user canary deployment

## Dependencies
- litellm-009
- litellm-022
- litellm-025

## Acceptance Criteria
- [ ] WebUI code updated with USE_LITELLM environment variable (default=false)
- [ ] Code conditionally routes to LiteLLM or Bedrock Gateway based on flag
- [ ] Per-user canary logic implemented (checks user_id against SSM canary user list)
- [ ] SSM parameter /prod/webui/use-litellm created with value false
- [ ] SSM parameter /prod/webui/litellm-canary-percentage created with value 0
- [ ] SSM parameter /prod/webui/litellm-canary-users created with empty value
- [ ] WebUI deployed with feature flag disabled (all traffic to Bedrock Gateway)
- [ ] WebUI logs show feature flag variable at startup
- [ ] Code changes reviewed and merged to main branch
- [ ] Rollback tested: Set USE_LITELLM=true, verify LiteLLM traffic in logs, set USE_LITELLM=false, verify Bedrock Gateway traffic within 30 seconds
- [ ] No code deployment required for rollback (SSM parameter change only)
- [ ] Rollback timing measured and documented: < 1 minute from parameter change to traffic switch

## Technical Notes
- Implementation location: backend/app/services/llm_client.py (or equivalent WebUI LLM client module)
- Feature flag logic:
  ```python
  canary_percentage = int(os.getenv("LITELLM_CANARY_PERCENTAGE", "0"))
  canary_users = get_canary_users()  # Reads from SSM /prod/webui/litellm-canary-users

  if os.getenv("USE_LITELLM", "false").lower() == "true":
      api_base = "http://litellm.prod.happyfamily.local:4000/v1"
  elif user_id in canary_users:
      api_base = "http://litellm.prod.happyfamily.local:4000/v1"
  elif canary_percentage > 0 and (hash(user_id) % 100) < canary_percentage:
      api_base = "http://litellm.prod.happyfamily.local:4000/v1"
  else:
      api_base = "http://bedrock-gateway.prod.happyfamily.local/api/v1"
  ```
- Percentage control: SSM parameter /prod/webui/litellm-canary-percentage (0-100)
- User selection: SSM parameter /prod/webui/litellm-canary-users (comma-separated IDs)
- Hash-based random sampling for percentage rollout (deterministic per user)
- Feature flag controlled via SSM parameter for instant rollback
- Keep Bedrock Gateway running during entire canary period
