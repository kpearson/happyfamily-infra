# Database Setup and Configuration

## Description

Create litellm_db database in existing RDS instance with proper user permissions
and security group configuration.

Key functions:

- create_database(name: str, user: str, password: str) -> DatabaseConfig: Create
  isolated database with user permissions using psql CREATE DATABASE and CREATE
  USER commands
- validate_connection(conn_string: str) -> bool: Test database accessibility
  from bastion host with SELECT 1 test query
- update_security_group(db_sg: str, client_sg: str, port: int = 5432) ->
  SecurityGroupRule: Allow ingress from LiteLLM security group to RDS using aws
  ec2 authorize-security-group-ingress

## Dependencies

None

## Acceptance Criteria

### Phase 1: Database Creation (EXECUTE SQL COMMANDS - NOT JUST DOCUMENTATION)
- [ ] Database litellm_db created: Execute `CREATE DATABASE litellm_db;` via psql connected to RDS
- [ ] User litellm_user created: Execute `CREATE USER litellm_user WITH PASSWORD '<generated-password>';`
- [ ] Permissions granted: Execute `GRANT ALL PRIVILEGES ON DATABASE litellm_db TO litellm_user;`
- [ ] Schema permissions granted: Connect to litellm_db and execute GRANT commands for schema, tables, sequences
- [ ] Database creation verified: `\l` in psql shows litellm_db database

### Phase 2: Security Group Update (EXECUTE AWS COMMAND)
- [ ] RDS security group ID identified: `aws ec2 describe-security-groups --profile happyfamily --region us-west-2` to find RDS security group
- [ ] Ingress rule added: `aws ec2 authorize-security-group-ingress --profile happyfamily --region us-west-2 --group-id <rds-sg> --protocol tcp --port 5432 --source-group <litellm-sg>` executed
- [ ] Security group rule verified: `aws ec2 describe-security-groups --profile happyfamily --region us-west-2 --group-ids <rds-sg>` shows ingress from LiteLLM security group

### Phase 3: Connection Testing (PROVES DATABASE IS ACCESSIBLE)
- [ ] SSH to bastion: `ssh ec2-user@16.144.41.74`
- [ ] Get RDS endpoint: `aws rds describe-db-instances --profile happyfamily --region us-west-2 --db-instance-identifier webui-db --query 'DBInstances[0].Endpoint.Address' --output text`
- [ ] Connection string tested from bastion host: `psql -h <rds-endpoint> -U litellm_user -d litellm_db -c "SELECT 1;"` returns successful result
- [ ] Password authentication works (connection succeeds without error)
- [ ] User permissions verified: Can create table, insert data, query (test with temporary table)

### Deliverable
OPERATIONAL DATABASE in RDS with user permissions configured, not just SQL scripts or documentation.

## Technical Notes

- Use existing webui-db RDS instance
- Create separate database litellm_db for isolation
- Generate secure password and store in SSM at /prod/litellm/database-url
- Schema will be auto-created by LiteLLM on first startup via Prisma migrations
- Connection format:
  postgresql://litellm_user:<password>@<rds-endpoint>:5432/litellm_db
