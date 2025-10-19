# Security Hardening and Compliance Review

## Description
Conduct security review of LiteLLM deployment, implement Grafana SSO, and ensure compliance with security policies

## Dependencies
- litellm-017

## Acceptance Criteria
- [ ] IAM roles reviewed for least privilege (no excessive permissions)
- [ ] Security groups reviewed for minimal required access
- [ ] Grafana SSO with Cognito implemented (optional, can defer to Phase 2)
- [ ] API key expiration policies configured
- [ ] Audit logging enabled for LiteLLM (all requests logged to database)
- [ ] Secrets rotation policy documented (master key, Grafana password, NOT salt key)
- [ ] Security review completed and signed off

## Technical Notes
- Review IAM policies: remove unnecessary permissions
- Grafana SSO: GF_AUTH_GENERIC_OAUTH_* environment variables
- API key rotation: Generate new master key, update SSM, rolling restart
- NEVER rotate LITELLM_SALT_KEY (breaks encrypted credentials)
- Audit trail: litellm_spend table has all requests with timestamps and metadata
