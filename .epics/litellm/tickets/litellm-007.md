# Configure LiteLLM Models via Web UI

## Description
Access LiteLLM Web UI and configure Bedrock models (claude-sonnet-4, claude-haiku) for production use.

Key functions:
- setup_port_forward(bastion_host: str, local_port: int, remote_dns: str, remote_port: int) -> SSHTunnel: Create SSH tunnel using ssh -L 4000:litellm.prod.happyfamily.local:4000 bastion
- configure_model(model_name: str, provider: str, model_id: str, region: str) -> ModelConfig: Add model via Web UI, storing configuration in litellm_modeltable
- test_model_request(api_base: str, model: str, api_key: str, prompt: str) -> APIResponse: Validate model with test OpenAI-compatible API call

## Dependencies
- litellm-006

## Acceptance Criteria
- [ ] LiteLLM Web UI accessible via bastion port forward (ssh -L 4000:litellm.prod.happyfamily.local:4000)
- [ ] Successfully logged in with master key from SSM parameter
- [ ] At least 2 models configured (claude-sonnet-4, claude-haiku) with provider=bedrock
- [ ] Models verified in database (SELECT model_name, litellm_provider FROM litellm_modeltable)
- [ ] Test API request successful with configured model using master key
- [ ] Models use IAM role authentication (no API key stored, leverages task role)
- [ ] Configuration persists after container restart

## Technical Notes
- Model configuration: Model Name=claude-sonnet-4, Provider=bedrock, Model ID=anthropic.claude-3-5-sonnet-20241022-v2:0, Region=us-west-2, API Key=(empty)
- Repeat for claude-haiku and other required models
- All config stored in database (litellm_modeltable), no config files needed
- Bedrock uses IAM role (AmazonBedrockFullAccess on task role), no credentials needed

Interface contract for litellm-008:
- Provides: litellm_modeltable rows with model_name=['claude-sonnet-4', 'claude-haiku']
- Provides: Web UI accessible at http://localhost:4000 via port forward (ssh -L 4000:litellm.prod.happyfamily.local:4000 bastion)
- Provides: Master key authentication working (from /prod/litellm/master-key SSM parameter)
- Consumer: litellm-008 will use these configured models to create virtual key with budget limits
