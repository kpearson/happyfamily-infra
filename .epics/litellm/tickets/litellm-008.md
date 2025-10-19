# Create Virtual API Key for WebUI

## Description
Generate LiteLLM virtual key for WebUI service with budget limits and store in SSM.

Key functions:
- create_virtual_key(master_key: str, models: List[str], budget_usd: float, duration_days: int, metadata: Dict) -> VirtualKey: Generate key via LiteLLM Web UI /key/generate endpoint with budget enforcement
- store_virtual_key(key: str, ssm_path: str = "/prod/webui/litellm-api-key") -> None: Store generated key in SSM Parameter Store as SecureString
- test_virtual_key(api_base: str, virtual_key: str, model: str) -> bool: Validate key works and budget tracking is active

## Dependencies
- litellm-007

## Acceptance Criteria
- [ ] Virtual key created via LiteLLM Web UI with models claude-sonnet-4 and claude-haiku
- [ ] Budget limit set to $1000 USD with 90-day duration
- [ ] Metadata added with service=webui tag
- [ ] Virtual key stored in SSM parameter /prod/webui/litellm-api-key as SecureString
- [ ] Test API request successful using virtual key (not master key)
- [ ] Key verified in database (litellm_verificationtoken table)
- [ ] Request logged to database with correct metadata

## Technical Notes
- Virtual key provides isolation from master key
- Budget enforcement at key level
- Can be rotated without affecting LiteLLM master key
- Metadata helps track usage by service
