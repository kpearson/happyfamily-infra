# Generate and Store SSM Secrets

## Description
Generate all required secrets (master key, salt key, database URL, Grafana password) and store in AWS SSM Parameter Store.

Key functions:
- generate_master_key(prefix: str = "sk-", length: int = 64) -> str: Generate LiteLLM master key with openssl rand -hex 32 and sk- prefix
- generate_salt_key(length: int = 64) -> str: Generate immutable encryption salt using openssl rand -hex 32 (NEVER rotate this key)
- store_parameter(name: str, value: str, type: str = "SecureString") -> str: Store parameter in SSM with KMS encryption using aws ssm put-parameter

## Dependencies
- litellm-001

## Acceptance Criteria

### Phase 1: Secret Generation (LOCAL OPERATIONS)
- [ ] Master key generated: `LITELLM_MASTER_KEY="sk-$(openssl rand -hex 32)"` executed, value captured
- [ ] Salt key generated: `LITELLM_SALT_KEY="$(openssl rand -hex 32)"` executed, value captured
- [ ] Grafana password generated: `GRAFANA_PASSWORD="$(openssl rand -base64 24)"` executed, value captured
- [ ] Database URL constructed with litellm_user password from litellm-001
- [ ] All secrets validated (correct length, format, prefix where applicable)

### Phase 2: SSM Parameter Creation (EXECUTE AWS COMMANDS)
- [ ] Database URL stored: `aws ssm put-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/database-url --value "<url>" --type SecureString` executed
- [ ] Master key stored: `aws ssm put-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/master-key --value "<key>" --type SecureString` executed
- [ ] Salt key stored: `aws ssm put-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/salt-key --value "<key>" --type SecureString` executed
- [ ] Grafana password stored: `aws ssm put-parameter --profile happyfamily --region us-west-2 --name /prod/grafana/admin-password --value "<pwd>" --type SecureString` executed

### Phase 3: Verification (PROVES PARAMETERS EXIST IN AWS)
- [ ] Database URL readable: `aws ssm get-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/database-url --with-decryption` returns parameter
- [ ] Master key readable: `aws ssm get-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/master-key --with-decryption` returns parameter (64 char with sk- prefix)
- [ ] Salt key readable: `aws ssm get-parameter --profile happyfamily --region us-west-2 --name /prod/litellm/salt-key --with-decryption` returns parameter (64 char hex)
- [ ] Grafana password readable: `aws ssm get-parameter --profile happyfamily --region us-west-2 --name /prod/grafana/admin-password --with-decryption` returns parameter
- [ ] All parameters encrypted (Type=SecureString in describe output)

### Phase 4: Documentation (CRITICAL FOR OPERATIONS)
- [ ] Salt key documented in docs/security/litellm-secrets.md with **WARNING: NEVER ROTATE THIS KEY**
- [ ] Salt key documented in password manager (1Password/LastPass) with "NEVER ROTATE" tag
- [ ] Documentation explains salt key encrypts stored credentials and rotation breaks all encrypted data
- [ ] All secrets documented in password manager for team access
- [ ] Runbook created for secret rotation procedures (master key and Grafana password only)

### Deliverable
STORED SECRETS in AWS SSM Parameter Store with proper documentation, not just generated values or scripts.

## Technical Notes
- Master key format: sk-$(openssl rand -hex 32)
- Salt key format: $(openssl rand -hex 32) - encrypts stored credentials, NEVER rotate
- Grafana password: $(openssl rand -base64 24)
- Use default KMS key or shared KMS key for encryption
- Document in password manager for team access
