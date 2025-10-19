# LiteLLM Gateway Deployment with Monitoring Infrastructure

**Epic:** Deploy LiteLLM as LLM Gateway replacement for Bedrock Gateway with Prometheus/Grafana monitoring

**Status:** Planning
**Priority:** High
**Estimated Effort:** 1-2 weeks
**Target Environment:** Production
**Application:** Steady Voice AI (https://steadyvoice.ai)
**Infrastructure Codename:** happyfamily

---

## Executive Summary

Deploy LiteLLM as a production-grade LLM gateway to replace the current Bedrock Gateway service for Steady Voice AI. LiteLLM provides advanced features including token tracking, rate limiting, budget management, and multi-provider support. This deployment includes a complete observability stack (Prometheus + Grafana) for real-time monitoring and dashboards.

### Business Value
- **Token Tracking:** Per-user, per-key token usage tracking with database persistence
- **Rate Limiting:** Configurable RPM/TPM limits per key, user, or team
- **Budget Management:** Spend limits and budget alerts
- **Multi-Provider Support:** Easy integration with OpenAI, Anthropic, Azure, etc. beyond just Bedrock
- **Observability:** Real-time metrics and dashboards for system health and usage
- **Cost Optimization:** Better visibility into LLM usage patterns

### Architecture Overview

```
┌─────────────┐
│   WebUI     │
│  (Port 8080)│
└──────┬──────┘
       │
       │ http://litellm.prod.happyfamily.local:4000/v1
       │
       ▼
┌─────────────────────────────────────┐
│       LiteLLM Gateway               │
│       (Port 4000)                   │
│  - Token tracking                   │
│  - Rate limiting                    │
│  - Budget management                │
│  - Virtual keys                     │
└──┬──────────────────────────────┬───┘
   │                              │
   │ Metrics                      │ Store data
   │ :4000/metrics                │
   ▼                              ▼
┌──────────────┐           ┌──────────────┐
│  Prometheus  │           │  PostgreSQL  │
│  (Port 9090) │           │  (RDS)       │
│              │           │  litellm_db  │
└──────┬───────┘           └──────────────┘
       │
       │ Data source
       │
       ▼
┌──────────────┐
│   Grafana    │
│  (Port 3000) │
│  via ALB     │
└──────────────┘
```

### Configuration Philosophy

This deployment follows a **"minimal bootstrap, operational flexibility"** approach:

**LiteLLM:** Database-driven configuration
- Bootstrap: 3 SSM parameters (database-url, master-key, salt-key)
- Operational: All models, keys, settings managed via Web UI
- No config files, no EFS, no custom images needed

**Prometheus:** Static file-based configuration
- Config file on EFS uses DNS-based service discovery
- Finds LiteLLM automatically via `litellm.prod.happyfamily.local`
- Minimal updates needed when adding services

**Grafana:** Hybrid configuration
- Bootstrap: 1 SSM parameter (admin-password)
- Datasources/dashboards: Provisioned via EFS
- User management: Via Web UI after deployment

**Infrastructure:** EC2-based, cost-efficient
- All tasks run on existing EC2 cluster (no Fargate)
- Uses existing ALB with path-based routing (no new ALB)
- Consolidates monitoring on single EFS filesystem

---

## Table of Contents

1. [Infrastructure Components](#1-infrastructure-components)
2. [Database Setup](#2-database-setup)
3. [LiteLLM Service](#3-litellm-service)
4. [Prometheus Service](#4-prometheus-service)
5. [Grafana Service](#5-grafana-service)
6. [Networking & Security](#6-networking--security)
7. [Configuration Management](#7-configuration-management)
8. [WebUI Migration](#8-webui-migration)
9. [Testing & Validation](#9-testing--validation)
10. [Rollout Plan](#10-rollout-plan)
11. [Monitoring & Alerts](#11-monitoring--alerts)
12. [Rollback Procedures](#12-rollback-procedures)
13. [Cost Analysis](#13-cost-analysis)
14. [Post-Deployment Tasks](#14-post-deployment-tasks)

---

## 1. Infrastructure Components

### 1.1 New AWS Resources

| Resource | Type | Purpose |
|----------|------|---------|
| LiteLLM Service | ECS Service | LLM Gateway |
| LiteLLM Task Definition | ECS Task | Container configuration |
| LiteLLM Security Group | EC2 Security Group | Network access control |
| Prometheus Service | ECS Service | Metrics collection |
| Prometheus Task Definition | ECS Task | Container configuration |
| Prometheus Security Group | EC2 Security Group | Network access control |
| Grafana Service | ECS Service | Metrics visualization |
| Grafana Task Definition | ECS Task | Container configuration |
| Grafana Security Group | EC2 Security Group | Network access control |
| Grafana Target Group | ALB Target Group | Load balancer routing |
| Grafana ALB Listener Rule | ALB Listener Rule | HTTP routing |
| LiteLLM Service Discovery | Service Discovery | Internal DNS |
| Prometheus Service Discovery | Service Discovery | Internal DNS |
| Grafana Service Discovery | Service Discovery | Internal DNS (optional - uses ALB) |
| Monitoring EFS | EFS File System | Persistent storage |
| LiteLLM Task Role | IAM Role | Runtime permissions |
| LiteLLM Task Execution Role | IAM Role | Container startup permissions |
| Grafana Task Role | IAM Role | Runtime permissions |
| Grafana Task Execution Role | IAM Role | Container startup permissions |
| LiteLLM Log Group | CloudWatch Logs | Application logs |
| Prometheus Log Group | CloudWatch Logs | Application logs |
| Grafana Log Group | CloudWatch Logs | Application logs |

### 1.2 Modified Resources

| Resource | Modification |
|----------|--------------|
| RDS PostgreSQL | Add `litellm_db` database |
| RDS Security Group | Add ingress from LiteLLM SG |
| WebUI Task Definition | Update OPENAI_API_BASE_URL |
| Shared Data Stack | Export RDS endpoint if not already |

### 1.3 CloudFormation Stacks

**New Stacks:**
1. `litellm-service-prod.yaml` - LiteLLM ECS service and dependencies
2. `monitoring-services-prod.yaml` - Prometheus + Grafana services

**Stack Dependencies:**
```
shared-infrastructure-prod (existing)
    ↓
shared-data-prod (existing)
    ↓
litellm-service-prod (NEW)
    ↓
monitoring-services-prod (NEW)
    ↓
webui-service-prod (existing - updated)
```

---

## 2. Database Setup

### 2.1 Database Configuration

**Option:** Create separate database in existing RDS instance

**Database Details:**
- **Instance:** `webui-db` (existing RDS instance)
- **Database Name:** `litellm_db`
- **User:** `litellm_user` (new user with limited permissions)
- **Password:** Generate secure password, store in SSM
- **Schema:** LiteLLM will auto-create via Prisma migrations

### 2.2 Database Creation Steps

**Manual Steps (run via bastion or RDS Query Editor):**

```sql
-- 1. Create database
CREATE DATABASE litellm_db;

-- 2. Create user
CREATE USER litellm_user WITH PASSWORD '<generated-password>';

-- 3. Grant permissions
GRANT ALL PRIVILEGES ON DATABASE litellm_db TO litellm_user;

-- 4. Connect to litellm_db and grant schema permissions
\c litellm_db
GRANT ALL ON SCHEMA public TO litellm_user;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO litellm_user;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO litellm_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO litellm_user;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO litellm_user;
```

### 2.3 Connection String Format

```
postgresql://litellm_user:<password>@<rds-endpoint>:5432/litellm_db
```

**Store in SSM Parameter:**
- **Path:** `/prod/litellm/database-url`
- **Type:** SecureString
- **KMS Key:** Use default or shared KMS key

### 2.4 RDS Security Group Update

Add ingress rule to existing RDS security group:
```yaml
- IpProtocol: tcp
  FromPort: 5432
  ToPort: 5432
  SourceSecurityGroupId: !Ref LiteLLMSecurityGroup
  Description: Allow LiteLLM service access to RDS
```

### 2.5 Database Schema

LiteLLM will auto-create tables on first startup:
- `litellm_verificationtoken` - API keys and authentication
- `litellm_usertable` - User management
- `litellm_teamtable` - Team management
- `litellm_spend` - Token usage and spend tracking
- `litellm_budgettable` - Budget limits
- `litellm_config` - Proxy configuration
- Plus additional tables for models, keys, etc.

**Initial Validation:**
```sql
-- After first LiteLLM startup, verify tables:
\dt
-- Should show ~15-20 tables
```

---

## 3. LiteLLM Service

### 3.1 ECS Service Configuration

**Service Name:** `LiteLLM-prod`
**Launch Type:** EC2
**Cluster:** HappyFamily (existing)
**Desired Count:** 1
**Deployment:** Rolling update (max 200%, min 50%)
**Health Check Grace Period:** 60 seconds

**Network Configuration:**
- **Network Mode:** awsvpc
- **Subnets:** Private subnets (same as other services)
- **Security Groups:** LiteLLMSecurityGroup
- **Public IP:** Disabled

### 3.2 Task Definition

**Family:** `LiteLLM-TaskDefinition-prod`
**CPU:** 512 (0.5 vCPU)
**Memory:** 1024 MB
**Network Mode:** awsvpc
**Requires Compatibilities:** EC2

**Container Definition:**
```yaml
Name: LiteLLM-container
Image: ghcr.io/berriai/litellm:v1.49.0  # Use specific version, not :latest
Essential: true
Cpu: 512
Memory: 1024
PortMappings:
  - ContainerPort: 4000
    Protocol: tcp

Environment:
  - Name: AWS_DEFAULT_REGION
    Value: !Ref AWS::Region
  - Name: ENVIRONMENT
    Value: prod
  - Name: STORE_MODEL_IN_DB
    Value: "True"
  - Name: PORT
    Value: "4000"

Secrets:
  - Name: DATABASE_URL
    ValueFrom: arn:aws:ssm:us-west-2:209479305950:parameter/prod/litellm/database-url
  - Name: LITELLM_MASTER_KEY
    ValueFrom: arn:aws:ssm:us-west-2:209479305950:parameter/prod/litellm/master-key
  - Name: LITELLM_SALT_KEY
    ValueFrom: arn:aws:ssm:us-west-2:209479305950:parameter/prod/litellm/salt-key

Command:
  - "--port"
  - "4000"
  - "--num_workers"
  - "2"
  # No --config flag: All configuration via database

HealthCheck:
  Command:
    - CMD-SHELL
    - wget --no-verbose --tries=1 http://localhost:4000/health/liveliness || exit 1
  Interval: 30
  Timeout: 10
  Retries: 3
  StartPeriod: 60

LogConfiguration:
  LogDriver: awslogs
  Options:
    awslogs-group: /ecs/LiteLLM-prod
    awslogs-region: us-west-2
    awslogs-stream-prefix: ecs
```

### 3.3 IAM Roles

**Task Execution Role:**
- **Name:** `LiteLLM-TaskExecutionRole-prod`
- **Managed Policies:**
  - `AmazonECSTaskExecutionRolePolicy`
- **Inline Policies:**
  - SSM Parameter access for `/prod/litellm/*`
  - KMS decrypt for SSM parameters

**Task Role:**
- **Name:** `LiteLLM-TaskRole-prod`
- **Managed Policies:**
  - `AmazonBedrockFullAccess`
- **Inline Policies:**
  - CloudWatch Logs write
  - S3 access to `happyfamily-prod-*` buckets (if needed)

### 3.4 Service Discovery

**Service Name:** `litellm`
**Namespace:** `prod.happyfamily.local` (existing)
**DNS Config:**
- Type: A
- TTL: 60
- Health Check: FailureThreshold = 1

**Resulting DNS:** `litellm.prod.happyfamily.local`

### 3.5 LiteLLM Configuration Strategy

**Approach:** Database-Driven Configuration with Minimal Bootstrap

**Bootstrap Configuration (SSM Parameters Only):**
- `/prod/litellm/database-url` - PostgreSQL connection string
- `/prod/litellm/master-key` - Admin API key for authentication
- `/prod/litellm/salt-key` - Encryption key for stored credentials (NEVER CHANGE)

**Operational Configuration (Database via Web UI):**
- Models: Added and managed via LiteLLM Web UI
- Virtual Keys: Created via UI or API
- Settings: Rate limits, budgets, routing rules all via UI
- Provider Credentials: Stored encrypted in database

**Why This Approach:**
- ✅ No config files to manage (EFS, S3, custom images)
- ✅ Dynamic updates without redeployment
- ✅ Secrets encrypted at rest in database
- ✅ Version controlled via database migrations
- ✅ Simple infrastructure (3 SSM parameters + database)

**Post-Deployment Configuration:**
After LiteLLM deploys, configure via Web UI:
1. Access UI: `http://litellm.prod.happyfamily.local:4000/ui` (via bastion)
2. Login with master key
3. Add models (Bedrock uses IAM role, no credentials needed)
4. Create virtual keys for WebUI
5. Configure settings (telemetry, rate limits, etc.)

**Example Model Configuration (via UI):**
```
Model Name: claude-sonnet-4
Provider: bedrock
Model ID: anthropic.claude-3-5-sonnet-20241022-v2:0
Region: us-west-2
API Key: (leave empty - uses IAM role)
```

**Image Version Management:**
```yaml
# CloudFormation parameter for easy updates
LiteLLMVersion:
  Type: String
  Default: "v1.49.0"  # Pin to specific version
  Description: LiteLLM image version

# Use in task definition
Image: !Sub 'ghcr.io/berriai/litellm:${LiteLLMVersion}'
```

**To Update LiteLLM Version:**
1. Test new version in staging
2. Take prod database snapshot
3. Update CloudFormation parameter
4. Deploy stack (rolling update)
5. Verify health and functionality
6. Database migrations auto-run on startup

**Database Schema:**
LiteLLM auto-creates and migrates tables:
- `litellm_modeltable` - Model configurations (encrypted)
- `litellm_verificationtoken` - Virtual keys and auth
- `litellm_spend` - Token usage tracking
- `litellm_config` - System settings

**Configuration Persistence:**
- All config survives container restarts
- Database is source of truth
- No manual reconfiguration needed
- Easy disaster recovery (restore DB snapshot)

### 3.6 Auto-Scaling Configuration

**Scaling Target:**
- Min Capacity: 1
- Max Capacity: 3
- Metric: CPU Utilization
- Target Value: 70%
- Scale Out Cooldown: 60 seconds
- Scale In Cooldown: 300 seconds

**CloudWatch Alarms:**
- High CPU (>80% for 5 minutes)
- High Memory (>80% for 5 minutes)
- High error rate (>5% for 5 minutes)

---

## 4. Prometheus Service

### 4.1 ECS Service Configuration

**Service Name:** `Prometheus-prod`
**Launch Type:** EC2
**Cluster:** HappyFamily (existing)
**Desired Count:** 1
**Deployment:** Rolling update

**Network Configuration:**
- **Network Mode:** awsvpc
- **Subnets:** Private subnets
- **Security Groups:** PrometheusSecurityGroup
- **Public IP:** Disabled

### 4.2 Task Definition

**Family:** `Prometheus-TaskDefinition-prod`
**CPU:** 256
**Memory:** 512 MB

**Container Definition:**
```yaml
Name: Prometheus-container
Image: prom/prometheus:latest
Essential: true
Cpu: 256
Memory: 512
PortMappings:
  - ContainerPort: 9090
    Protocol: tcp

Command:
  - "--config.file=/etc/prometheus/prometheus.yml"
  - "--storage.tsdb.path=/prometheus"
  - "--storage.tsdb.retention.time=15d"
  - "--web.console.libraries=/usr/share/prometheus/console_libraries"
  - "--web.console.templates=/usr/share/prometheus/consoles"

MountPoints:
  - SourceVolume: prometheus-data
    ContainerPath: /prometheus
  - SourceVolume: prometheus-config
    ContainerPath: /etc/prometheus
    ReadOnly: true

HealthCheck:
  Command:
    - CMD-SHELL
    - wget --no-verbose --tries=1 http://localhost:9090/-/healthy || exit 1
  Interval: 30
  Timeout: 5
  Retries: 3
  StartPeriod: 30

LogConfiguration:
  LogDriver: awslogs
  Options:
    awslogs-group: /ecs/Prometheus-prod
    awslogs-region: us-west-2
    awslogs-stream-prefix: ecs
```

**Volumes:**
```yaml
Volumes:
  - Name: prometheus-data
    EFSVolumeConfiguration:
      FileSystemId: !Ref MonitoringEFS
      TransitEncryption: ENABLED
      AuthorizationConfig:
        AccessPointId: !Ref PrometheusDataAccessPoint

  - Name: prometheus-config
    EFSVolumeConfiguration:
      FileSystemId: !Ref MonitoringEFS
      TransitEncryption: ENABLED
      AuthorizationConfig:
        AccessPointId: !Ref PrometheusConfigAccessPoint
```

### 4.3 Prometheus Configuration

**File:** `prometheus.yml` (stored on EFS at `/etc/prometheus/prometheus.yml`)

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  external_labels:
    environment: 'prod'
    cluster: 'happyfamily'

scrape_configs:
  - job_name: 'litellm'
    static_configs:
      - targets: ['litellm.prod.happyfamily.local:4000']
    metrics_path: '/metrics'
    scrape_interval: 10s
    scrape_timeout: 5s
```

### 4.4 EFS Configuration

**EFS File System:**
- **Name:** `monitoring-efs-prod`
- **Performance Mode:** General Purpose
- **Throughput Mode:** Bursting
- **Encryption:** Enabled (at rest)
- **Lifecycle Management:** 30 days to IA

**Access Points:**
1. **Prometheus Data:**
   - Path: `/prometheus-data`
   - Permissions: 1000:1000 (prometheus user)

2. **Prometheus Config:**
   - Path: `/prometheus-config`
   - Permissions: 1000:1000 (prometheus user)

3. **Grafana Data:**
   - Path: `/grafana-data`
   - Permissions: 472:472 (grafana user)

**EFS Mount Targets:**
- Create in all private subnets for high availability

### 4.5 Service Discovery

**Service Name:** `prometheus`
**Namespace:** `prod.happyfamily.local`
**Resulting DNS:** `prometheus.prod.happyfamily.local`

---

## 5. Grafana Service

### 5.1 ECS Service Configuration

**Service Name:** `Grafana-prod`
**Launch Type:** EC2
**Cluster:** HappyFamily
**Desired Count:** 1
**Health Check Grace Period:** 60 seconds

**Network Configuration:**
- **Network Mode:** bridge (to use ALB with dynamic ports)
- **Security Groups:** GrafanaSecurityGroup

### 5.2 Task Definition

**Family:** `Grafana-TaskDefinition-prod`
**CPU:** 256
**Memory:** 512 MB
**Network Mode:** bridge

**Container Definition:**
```yaml
Name: Grafana-container
Image: grafana/grafana:latest
Essential: true
Cpu: 256
Memory: 512
PortMappings:
  - ContainerPort: 3000
    HostPort: 0  # Dynamic port mapping
    Protocol: tcp

Environment:
  - Name: GF_SERVER_ROOT_URL
    Value: https://steadyvoice.ai/grafana
  - Name: GF_SERVER_SERVE_FROM_SUB_PATH
    Value: "true"
  - Name: GF_SERVER_DOMAIN
    Value: steadyvoice.ai
  - Name: GF_AUTH_DISABLE_LOGIN_FORM
    Value: "false"
  - Name: GF_SECURITY_ALLOW_EMBEDDING
    Value: "true"
  - Name: GF_USERS_ALLOW_SIGN_UP
    Value: "false"
  - Name: GF_USERS_AUTO_ASSIGN_ORG
    Value: "true"
  - Name: GF_USERS_AUTO_ASSIGN_ORG_ROLE
    Value: "Viewer"

Secrets:
  - Name: GF_SECURITY_ADMIN_PASSWORD
    ValueFrom: arn:aws:ssm:us-west-2:209479305950:parameter/prod/grafana/admin-password

MountPoints:
  - SourceVolume: grafana-data
    ContainerPath: /var/lib/grafana

HealthCheck:
  Command:
    - CMD-SHELL
    - wget --no-verbose --tries=1 http://localhost:3000/api/health || exit 1
  Interval: 30
  Timeout: 10
  Retries: 3
  StartPeriod: 60

LogConfiguration:
  LogDriver: awslogs
  Options:
    awslogs-group: /ecs/Grafana-prod
    awslogs-region: us-west-2
    awslogs-stream-prefix: ecs
```

**Volumes:**
```yaml
Volumes:
  - Name: grafana-data
    EFSVolumeConfiguration:
      FileSystemId: !Ref MonitoringEFS
      TransitEncryption: ENABLED
      AuthorizationConfig:
        AccessPointId: !Ref GrafanaDataAccessPoint
```

### 5.3 ALB Integration

**Target Group:**
- **Name:** `Grafana-TG-prod`
- **Port:** 3000
- **Protocol:** HTTP
- **Target Type:** instance (for bridge mode)
- **Health Check Path:** `/api/health`
- **Health Check Interval:** 30s
- **Healthy Threshold:** 2
- **Unhealthy Threshold:** 3

**ALB Listener Rule:**
```yaml
Priority: 50  # Lower than WebUI (100)
Conditions:
  - Field: path-pattern
    Values:
      - /grafana*
Actions:
  - Type: forward
    TargetGroupArn: !Ref GrafanaTargetGroup
```

**Access URL:** `https://steadyvoice.ai/grafana`

### 5.4 Grafana Data Sources (Provisioned)

**File:** Store on EFS at `/var/lib/grafana/provisioning/datasources/prometheus.yaml`

```yaml
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus.prod.happyfamily.local:9090
    isDefault: true
    editable: false
```

### 5.5 Grafana Dashboards (Provisioned)

**Dashboard Provider:**
**File:** `/var/lib/grafana/provisioning/dashboards/litellm.yaml`

```yaml
apiVersion: 1

providers:
  - name: 'LiteLLM'
    orgId: 1
    folder: 'LiteLLM'
    type: file
    disableDeletion: false
    updateIntervalSeconds: 10
    allowUiUpdates: true
    options:
      path: /var/lib/grafana/dashboards
```

**Dashboard JSON:**
- Import from: `litellm/cookbook/litellm_proxy_server/grafana_dashboard/dashboard_v2/litellm_dashboard_v2.json`
- Store on EFS at: `/var/lib/grafana/dashboards/litellm.json`

### 5.6 Grafana Authentication

**Phase 1: Basic Auth**
- Admin username: `admin`
- Admin password: Generated, stored in SSM `/prod/grafana/admin-password`

**Phase 2 (Future): Cognito SSO** (Optional)
```yaml
Environment:
  - Name: GF_AUTH_GENERIC_OAUTH_ENABLED
    Value: "true"
  - Name: GF_AUTH_GENERIC_OAUTH_NAME
    Value: "Cognito"
  - Name: GF_AUTH_GENERIC_OAUTH_CLIENT_ID
    ValueFrom: /prod/grafana/oauth-client-id
  - Name: GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET
    ValueFrom: /prod/grafana/oauth-client-secret
  - Name: GF_AUTH_GENERIC_OAUTH_AUTH_URL
    Value: https://happyfamily.auth.us-west-2.amazoncognito.com/oauth2/authorize
  - Name: GF_AUTH_GENERIC_OAUTH_TOKEN_URL
    Value: https://happyfamily.auth.us-west-2.amazoncognito.com/oauth2/token
```

---

## 6. Networking & Security

### 6.1 Security Groups

#### LiteLLM Security Group
```yaml
GroupName: LiteLLM-SecurityGroup-prod
Description: Security group for LiteLLM ECS service

Ingress:
  # From WebUI for API calls
  - IpProtocol: tcp
    FromPort: 4000
    ToPort: 4000
    SourceSecurityGroupId: !ImportValue webui-service-prod-security-group
    Description: Allow WebUI to access LiteLLM API

  # From Prometheus for metrics scraping
  - IpProtocol: tcp
    FromPort: 4000
    ToPort: 4000
    SourceSecurityGroupId: !Ref PrometheusSecurityGroup
    Description: Allow Prometheus to scrape metrics

  # From ECS instances for service mesh
  - IpProtocol: tcp
    FromPort: 4000
    ToPort: 4000
    SourceSecurityGroupId: !ImportValue shared-infrastructure-prod-ecs-instance-sg
    Description: Allow ECS instances to access service

Egress:
  # Allow all outbound (for Bedrock API, RDS, AWS services)
  - IpProtocol: -1
    CidrIp: 0.0.0.0/0
    Description: Allow all outbound traffic
```

#### Prometheus Security Group
```yaml
GroupName: Prometheus-SecurityGroup-prod
Description: Security group for Prometheus monitoring

Ingress:
  # From Grafana for data source queries
  - IpProtocol: tcp
    FromPort: 9090
    ToPort: 9090
    SourceSecurityGroupId: !Ref GrafanaSecurityGroup
    Description: Allow Grafana to query Prometheus

  # From ECS instances for debugging
  - IpProtocol: tcp
    FromPort: 9090
    ToPort: 9090
    SourceSecurityGroupId: !ImportValue shared-infrastructure-prod-ecs-instance-sg
    Description: Allow ECS instances access for debugging

Egress:
  # To LiteLLM for metrics scraping
  - IpProtocol: tcp
    FromPort: 4000
    ToPort: 4000
    DestinationSecurityGroupId: !Ref LiteLLMSecurityGroup
    Description: Allow Prometheus to scrape LiteLLM metrics

  # To EFS for storage
  - IpProtocol: tcp
    FromPort: 2049
    ToPort: 2049
    DestinationSecurityGroupId: !Ref MonitoringEFSSecurityGroup
    Description: Allow access to EFS
```

#### Grafana Security Group
```yaml
GroupName: Grafana-SecurityGroup-prod
Description: Security group for Grafana dashboards

Ingress:
  # From ALB for web traffic
  - IpProtocol: tcp
    FromPort: 3000
    ToPort: 3000
    SourceSecurityGroupId: !ImportValue shared-infrastructure-prod-alb-sg
    Description: Allow ALB to forward requests to Grafana

  # From ECS instances for dynamic port mapping
  - IpProtocol: tcp
    FromPort: 32768
    ToPort: 65535
    SourceSecurityGroupId: !ImportValue shared-infrastructure-prod-alb-sg
    Description: Allow ALB to access dynamic ports

Egress:
  # To Prometheus for data source
  - IpProtocol: tcp
    FromPort: 9090
    ToPort: 9090
    DestinationSecurityGroupId: !Ref PrometheusSecurityGroup
    Description: Allow Grafana to query Prometheus

  # To EFS for storage
  - IpProtocol: tcp
    FromPort: 2049
    ToPort: 2049
    DestinationSecurityGroupId: !Ref MonitoringEFSSecurityGroup
    Description: Allow access to EFS

  # For downloading plugins
  - IpProtocol: tcp
    FromPort: 443
    ToPort: 443
    CidrIp: 0.0.0.0/0
    Description: Allow HTTPS for plugin downloads
```

#### EFS Security Group
```yaml
GroupName: MonitoringEFS-SecurityGroup-prod
Description: Security group for monitoring EFS

Ingress:
  # From Prometheus
  - IpProtocol: tcp
    FromPort: 2049
    ToPort: 2049
    SourceSecurityGroupId: !Ref PrometheusSecurityGroup
    Description: Allow Prometheus to mount EFS

  # From Grafana
  - IpProtocol: tcp
    FromPort: 2049
    ToPort: 2049
    SourceSecurityGroupId: !Ref GrafanaSecurityGroup
    Description: Allow Grafana to mount EFS

Egress:
  - IpProtocol: -1
    CidrIp: 0.0.0.0/0
    Description: Allow all outbound
```

### 6.2 RDS Security Group Update

**Stack:** `shared-data-infrastructure.yaml`

Add new ingress rule:
```yaml
- IpProtocol: tcp
  FromPort: 5432
  ToPort: 5432
  SourceSecurityGroupId: !ImportValue litellm-service-prod-security-group
  Description: Allow LiteLLM access to PostgreSQL
```

### 6.3 Service Discovery Integration

All services registered in namespace: `prod.happyfamily.local`

**DNS Records:**
- `litellm.prod.happyfamily.local` → LiteLLM tasks
- `prometheus.prod.happyfamily.local` → Prometheus tasks
- `grafana.prod.happyfamily.local` → Grafana tasks (optional, uses ALB)

---

## 7. Configuration Management

### 7.1 SSM Parameters

**LiteLLM Bootstrap Parameters (Required):**

| Parameter Path | Type | Description | Example |
|---------------|------|-------------|---------|
| `/prod/litellm/database-url` | SecureString | PostgreSQL connection string | `postgresql://litellm_user:***@webui-db.abc.rds.amazonaws.com:5432/litellm_db` |
| `/prod/litellm/master-key` | SecureString | Master API key for admin access | `sk-1234567890abcdef...` (64 chars) |
| `/prod/litellm/salt-key` | SecureString | Encryption key for stored credentials | `abcdef123456...` (64 chars) **NEVER CHANGE** |

**Grafana Parameters:**

| Parameter Path | Type | Description |
|---------------|------|-------------|
| `/prod/grafana/admin-password` | SecureString | Admin password |
| `/prod/grafana/oauth-client-id` | SecureString | Cognito client ID (future) |
| `/prod/grafana/oauth-client-secret` | SecureString | Cognito secret (future) |

**Note:** All other LiteLLM configuration (models, keys, settings) is managed via Web UI and stored in the database.

### 7.2 Monitoring Configuration Files (EFS)

**Approach:** Store Prometheus/Grafana configs on EFS, mount to containers

**EFS Structure:**
```
/monitoring-efs/
├── prometheus-config/
│   └── prometheus.yml
├── prometheus-data/
│   └── (time-series data)
├── grafana-data/
│   ├── grafana.db
│   ├── plugins/
│   ├── provisioning/
│   │   ├── datasources/
│   │   │   └── prometheus.yaml
│   │   └── dashboards/
│   │       └── litellm.yaml
│   └── dashboards/
│       └── litellm.json
```

**Initial Setup Script:**

Create script to populate EFS on first deployment:

```bash
#!/bin/bash
# scripts/setup-monitoring-efs.sh

EFS_ID="fs-xxxxx"
MOUNT_POINT="/mnt/monitoring-efs"

# Mount EFS
sudo mount -t efs -o tls ${EFS_ID}:/ ${MOUNT_POINT}

# Create directory structure
sudo mkdir -p ${MOUNT_POINT}/prometheus-config
sudo mkdir -p ${MOUNT_POINT}/prometheus-data
sudo mkdir -p ${MOUNT_POINT}/grafana-data/provisioning/datasources
sudo mkdir -p ${MOUNT_POINT}/grafana-data/provisioning/dashboards
sudo mkdir -p ${MOUNT_POINT}/grafana-data/dashboards

# Copy configuration files
sudo cp prometheus.yml ${MOUNT_POINT}/prometheus-config/
sudo cp datasources.yaml ${MOUNT_POINT}/grafana-data/provisioning/datasources/
sudo cp dashboard-provider.yaml ${MOUNT_POINT}/grafana-data/provisioning/dashboards/
sudo cp litellm-dashboard.json ${MOUNT_POINT}/grafana-data/dashboards/

# Set permissions
sudo chown -R 1000:1000 ${MOUNT_POINT}/prometheus-*
sudo chown -R 472:472 ${MOUNT_POINT}/grafana-data

# Unmount
sudo umount ${MOUNT_POINT}
```

**Note:** LiteLLM does NOT use EFS - all configuration stored in database via Web UI.

---

## 8. WebUI Migration

### 8.1 Current Configuration

**File:** `cloudformation/webui-service.yaml`

**Current (lines 238-243):**
```yaml
- Name: OPENAI_API_BASE_URL
  Value: !Sub
    - "${ServiceDiscoveryUrl}/api/v1"
    - ServiceDiscoveryUrl:
        Fn::ImportValue: !Sub "bedrock-gateway-service-${Environment}-service-discovery-url"
```

### 8.2 New Configuration

**Option A: Direct Service Discovery (Recommended for Phase 1)**
```yaml
- Name: OPENAI_API_BASE_URL
  Value: http://litellm.prod.happyfamily.local:4000/v1
```

**Option B: Via SSM Parameter (Recommended for Phase 2+)**
```yaml
- Name: OPENAI_API_BASE_URL
  ValueFrom: !Sub "arn:aws:ssm:${AWS::Region}:${AWS::AccountId}:parameter/prod/litellm/api-base-url"
```

### 8.3 Authentication Configuration

**Current:** Simple API key in header
```python
headers = {"Authorization": f"Bearer {API_KEY}"}
```

**New with LiteLLM:** Use LiteLLM virtual keys (after setup)
```python
# WebUI connects with LiteLLM virtual key
headers = {"Authorization": f"Bearer {LITELLM_VIRTUAL_KEY}"}
```

**For Phase 1:** Use master key directly
```yaml
Secrets:
  - Name: OPENAI_API_KEY
    ValueFrom: !Sub "arn:aws:ssm:${AWS::Region}:${AWS::AccountId}:parameter/prod/litellm/master-key"
```

### 8.4 Migration Steps

1. **Deploy LiteLLM** (doesn't affect WebUI yet)
2. **Test LiteLLM** independently with curl/Postman
3. **Update WebUI task definition** with new OPENAI_API_BASE_URL
4. **Deploy WebUI** with new configuration
5. **Monitor WebUI logs** for connection issues
6. **Validate requests** are flowing through LiteLLM
7. **Keep Bedrock Gateway** running for quick rollback
8. **After 1 week validation:** Remove Bedrock Gateway

---

## 9. Testing & Validation

### 9.1 Pre-Deployment Testing

**Database Setup:**
- [ ] Database created in RDS
- [ ] User created with proper permissions
- [ ] Connection string tested from bastion
- [ ] SSM parameters created (3 for LiteLLM, 1 for Grafana)

**Monitoring Configuration Files:**
- [ ] prometheus.yml validates (use `promtool check config`)
- [ ] EFS created and mounted
- [ ] Prometheus/Grafana config files copied to EFS
- [ ] Permissions set correctly on EFS
- [ ] Note: No LiteLLM config file needed (database-driven)

**CloudFormation Templates:**
- [ ] Linting passes (`cfn-lint`)
- [ ] Templates validate (`aws cloudformation validate-template`)
- [ ] Parameter defaults set
- [ ] Outputs defined correctly

### 9.2 Post-Deployment Testing

#### LiteLLM Service Tests

**Health Check:**
```bash
curl http://litellm.prod.happyfamily.local:4000/health/liveliness
# Expected: {"status": "healthy"}
```

**API Test (with master key):**
```bash
curl http://litellm.prod.happyfamily.local:4000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer sk-<master-key>" \
  -d '{
    "model": "claude-sonnet-4",
    "messages": [{"role": "user", "content": "Hello"}]
  }'
```

**Expected Response:**
```json
{
  "id": "chatcmpl-xxx",
  "object": "chat.completion",
  "created": 1234567890,
  "model": "claude-sonnet-4",
  "choices": [...],
  "usage": {
    "prompt_tokens": 10,
    "completion_tokens": 20,
    "total_tokens": 30
  }
}
```

**Database Verification:**
```sql
-- Check that request was logged
SELECT * FROM litellm_spend ORDER BY startTime DESC LIMIT 10;

-- Should show recent requests with token counts
```

**Metrics Endpoint:**
```bash
curl http://litellm.prod.happyfamily.local:4000/metrics
# Should return Prometheus metrics
```

#### Prometheus Tests

**Health Check:**
```bash
curl http://prometheus.prod.happyfamily.local:9090/-/healthy
# Expected: Prometheus is Healthy.
```

**Targets Check:**
```bash
curl http://prometheus.prod.happyfamily.local:9090/api/v1/targets
# Should show litellm target as "up"
```

**Query Test:**
```bash
curl 'http://prometheus.prod.happyfamily.local:9090/api/v1/query?query=up'
# Should return metric data
```

#### Grafana Tests

**Web Access:**
```
https://steadyvoice.ai/grafana
# Should load Grafana login page
```

**Login:**
- Username: `admin`
- Password: From SSM `/prod/grafana/admin-password`

**Data Source Test:**
- Navigate to Configuration → Data Sources → Prometheus
- Click "Test" button
- Should show: "Data source is working"

**Dashboard Test:**
- Navigate to Dashboards → LiteLLM folder
- Open LiteLLM dashboard
- Should show panels with data (may be empty initially)

#### End-to-End WebUI Test

**After WebUI deployment:**

1. **Login to Steady Voice AI:** `https://steadyvoice.ai`
2. **Create new chat**
3. **Send message:** "Hello, how are you?"
4. **Verify response** received
5. **Check LiteLLM logs:**
   ```bash
   aws logs tail /ecs/LiteLLM-prod --follow
   # Should show request/response logs
   ```
6. **Check database:**
   ```sql
   SELECT * FROM litellm_spend ORDER BY startTime DESC LIMIT 1;
   # Should show the request just made
   ```
7. **Check Grafana dashboard:**
   - Refresh LiteLLM dashboard
   - Should show request in metrics

### 9.3 Load Testing

**Tool:** `locust` or `k6`

**Test Scenarios:**
1. **Sustained Load:** 10 requests/second for 10 minutes
2. **Burst Load:** 50 requests/second for 1 minute
3. **Concurrent Users:** 20 concurrent chat sessions

**Metrics to Monitor:**
- Response time (p50, p95, p99)
- Error rate
- CPU utilization
- Memory utilization
- Database connections

**Success Criteria:**
- p95 response time < 2 seconds
- Error rate < 1%
- CPU utilization < 70%
- No database connection pool exhaustion

### 9.4 Failure Testing

**Test Scenarios:**

1. **Database Failure:**
   - Stop database temporarily
   - Expected: LiteLLM returns 503 errors
   - Expected: Health checks fail
   - Recovery: Restart database, verify automatic recovery

2. **Task Failure:**
   - Stop LiteLLM task manually
   - Expected: ECS restarts task automatically
   - Expected: < 30 seconds downtime
   - Expected: WebUI gets 503, retries successfully

3. **Bedrock API Failure:**
   - Simulate Bedrock throttling (high request rate)
   - Expected: LiteLLM retries with exponential backoff
   - Expected: Some requests succeed after retries

4. **Prometheus Down:**
   - Stop Prometheus task
   - Expected: LiteLLM continues to function
   - Expected: Metrics not collected (gaps in Grafana)
   - Expected: No impact on API requests

5. **Grafana Down:**
   - Stop Grafana task
   - Expected: No impact on LiteLLM or WebUI
   - Expected: Dashboard unavailable

---

## 10. Rollout Plan

### 10.1 Phase 1: Infrastructure Deployment (Day 1-2)

**Goal:** Deploy all infrastructure without affecting production

**Tasks:**
1. ✅ Create database in RDS
2. ✅ Generate and store secrets in SSM
3. ✅ Create EFS and populate configuration files
4. ✅ Deploy `litellm-service-prod` CloudFormation stack
5. ✅ Deploy `monitoring-services-prod` CloudFormation stack
6. ✅ Verify all services are healthy
7. ✅ Run post-deployment tests

**Acceptance Criteria (Must Pass All):**

1. **Database accessible:**
   ```bash
   psql -h <rds-endpoint> -U litellm_user -d litellm_db -c "SELECT 1;"
   # Expected: Returns "1"
   ```

2. **SSM parameters exist and readable:**
   ```bash
   aws ssm get-parameter --name /prod/litellm/database-url --with-decryption
   aws ssm get-parameter --name /prod/litellm/master-key --with-decryption
   aws ssm get-parameter --name /prod/litellm/salt-key --with-decryption
   aws ssm get-parameter --name /prod/grafana/admin-password --with-decryption
   # Expected: All 4 parameters return values without error
   ```

3. **CloudFormation stacks deployed successfully:**
   ```bash
   aws cloudformation describe-stacks --stack-name litellm-service-prod --query 'Stacks[0].StackStatus'
   # Expected: "CREATE_COMPLETE" or "UPDATE_COMPLETE"

   aws cloudformation describe-stacks --stack-name monitoring-services-prod --query 'Stacks[0].StackStatus'
   # Expected: "CREATE_COMPLETE" or "UPDATE_COMPLETE"
   ```

4. **All ECS services running with healthy tasks:**
   ```bash
   aws ecs describe-services --cluster HappyFamily --services LiteLLM-prod \
     --query 'services[0].[runningCount,desiredCount]'
   # Expected: [1, 1]

   aws ecs describe-services --cluster HappyFamily --services Prometheus-prod \
     --query 'services[0].[runningCount,desiredCount]'
   # Expected: [1, 1]

   aws ecs describe-services --cluster HappyFamily --services Grafana-prod \
     --query 'services[0].[runningCount,desiredCount]'
   # Expected: [1, 1]
   ```

5. **Service Discovery DNS resolving:**
   ```bash
   dig +short litellm.prod.happyfamily.local
   # Expected: Returns private IP address

   dig +short prometheus.prod.happyfamily.local
   # Expected: Returns private IP address
   ```

6. **Health endpoints responding:**
   ```bash
   curl -s http://litellm.prod.happyfamily.local:4000/health/liveliness | jq .
   # Expected: {"status": "healthy"} or similar

   curl -s http://prometheus.prod.happyfamily.local:9090/-/healthy
   # Expected: "Prometheus is Healthy."

   curl -s https://steadyvoice.ai/grafana/api/health | jq .
   # Expected: {"database": "ok", "version": "..."}
   ```

7. **LiteLLM database tables created:**
   ```bash
   psql -h <rds-endpoint> -U litellm_user -d litellm_db -c "\dt" | grep litellm_
   # Expected: 15-20 tables starting with "litellm_"
   ```

8. **EFS mounted and accessible:**
   ```bash
   aws efs describe-file-systems --query 'FileSystems[?Name==`monitoring-efs-prod`].FileSystemId'
   # Expected: Returns EFS ID

   # From ECS instance:
   ls /mnt/efs/prometheus-config/prometheus.yml
   # Expected: File exists
   ```

9. **Security groups configured correctly:**
   ```bash
   aws ec2 describe-security-groups --filters "Name=group-name,Values=LiteLLM-SecurityGroup-prod" \
     --query 'SecurityGroups[0].IpPermissions[*].[FromPort,ToPort,IpProtocol]'
   # Expected: Shows port 4000 TCP ingress rules
   ```

10. **No CloudWatch alarms in ALARM state:**
    ```bash
    aws cloudwatch describe-alarms --alarm-name-prefix "LiteLLM" \
      --query 'MetricAlarms[?StateValue==`ALARM`].[AlarmName,StateValue]'
    # Expected: Empty array or no alarms yet
    ```

**Risk:** Low - No impact on production WebUI

**Exit Criteria:** All 10 acceptance criteria pass. If any fail, do not proceed to Phase 2.

### 10.2 Phase 2: LiteLLM Configuration via Web UI (Day 2-3)

**Goal:** Configure LiteLLM with models and test API

**Tasks:**
1. ✅ Access LiteLLM UI (via bastion or port forward)
   ```bash
   ssh -L 4000:litellm.prod.happyfamily.local:4000 bastion-host
   # Open http://localhost:4000/ui in browser
   ```
2. ✅ Login with master key (from SSM parameter)
3. ✅ Add Bedrock models via UI:
   - Navigate to "Models" tab
   - Click "Add Model"
   - Configure:
     - Model Name: `claude-sonnet-4`
     - Provider: `bedrock`
     - Model ID: `anthropic.claude-3-5-sonnet-20241022-v2:0`
     - Region: `us-west-2`
     - API Key: (leave empty - uses IAM role)
   - Save
   - Repeat for claude-haiku and other models
4. ✅ Create virtual key for WebUI via UI:
   - Navigate to "Keys" tab
   - Click "Generate Key"
   - Select models: `claude-sonnet-4`, `claude-haiku`
   - Set budget: `1000` USD
   - Set duration: `90d`
   - Add metadata: `{"service": "webui"}`
   - Generate and copy key
5. ✅ Store virtual key in SSM:
   ```bash
   aws ssm put-parameter \
     --name /prod/webui/litellm-api-key \
     --value "sk-abc123..." \
     --type SecureString
   ```
6. ✅ Test API with curl from bastion:
   ```bash
   curl http://litellm.prod.happyfamily.local:4000/v1/chat/completions \
     -H "Authorization: Bearer sk-abc123..." \
     -H "Content-Type: application/json" \
     -d '{"model":"claude-sonnet-4","messages":[{"role":"user","content":"test"}]}'
   ```
7. ✅ Verify requests logged to database
8. ✅ Check Prometheus metrics collection
9. ✅ Verify Grafana dashboards showing data

**Acceptance Criteria (Must Pass All):**

1. **LiteLLM Web UI accessible:**
   ```bash
   # From bastion with port forward:
   curl -s http://localhost:4000/ui | grep -q "LiteLLM"
   # Expected: Exit code 0 (found)
   ```

2. **Models configured in database:**
   ```sql
   SELECT model_name, litellm_provider FROM litellm_modeltable;
   # Expected: At least 2 rows (claude-sonnet-4, claude-haiku)
   # Expected: litellm_provider = 'bedrock'
   ```

3. **Virtual key created and stored:**
   ```bash
   aws ssm get-parameter --name /prod/webui/litellm-api-key --with-decryption \
     --query 'Parameter.Value' --output text | grep -q "^sk-"
   # Expected: Exit code 0 (key starts with sk-)
   ```

4. **API accepts requests with virtual key:**
   ```bash
   VKEY=$(aws ssm get-parameter --name /prod/webui/litellm-api-key --with-decryption --query 'Parameter.Value' --output text)
   curl -s http://litellm.prod.happyfamily.local:4000/v1/chat/completions \
     -H "Authorization: Bearer $VKEY" \
     -H "Content-Type: application/json" \
     -d '{"model":"claude-sonnet-4","messages":[{"role":"user","content":"test"}]}' \
     | jq -e '.choices[0].message.content'
   # Expected: Returns non-empty content, exit code 0
   ```

5. **Requests logged to database:**
   ```sql
   SELECT COUNT(*) FROM litellm_spend WHERE created_at > NOW() - INTERVAL '5 minutes';
   # Expected: >= 1 (from test request above)
   ```

6. **Token tracking working:**
   ```sql
   SELECT model, total_tokens, prompt_tokens, completion_tokens
   FROM litellm_spend
   ORDER BY created_at DESC
   LIMIT 1;
   # Expected: All token fields > 0
   ```

7. **Prometheus scraping LiteLLM metrics:**
   ```bash
   curl -s http://prometheus.prod.happyfamily.local:9090/api/v1/targets \
     | jq -r '.data.activeTargets[] | select(.labels.job=="litellm") | .health'
   # Expected: "up"
   ```

8. **LiteLLM metrics endpoint returning data:**
   ```bash
   curl -s http://litellm.prod.happyfamily.local:4000/metrics | grep -q "litellm_"
   # Expected: Exit code 0 (metrics found)
   ```

9. **Grafana can query Prometheus:**
   ```bash
   # Login to Grafana UI, navigate to: Configuration → Data Sources → Prometheus → Test
   # Or via API:
   GRAF_PASS=$(aws ssm get-parameter --name /prod/grafana/admin-password --with-decryption --query 'Parameter.Value' --output text)
   curl -s -u "admin:$GRAF_PASS" "https://steadyvoice.ai/grafana/api/datasources/1" \
     | jq -e '.url | contains("prometheus")'
   # Expected: Exit code 0
   ```

10. **Grafana dashboards show LiteLLM data:**
    ```bash
    # Navigate to Dashboards → LiteLLM in UI
    # Verify at least one panel shows data (may take 1-2 minutes for first metrics)
    # Or check via API:
    curl -s -u "admin:$GRAF_PASS" "https://steadyvoice.ai/grafana/api/search?query=litellm" \
      | jq -e 'length > 0'
    # Expected: Exit code 0 (dashboard exists)
    ```

**Risk:** Low - Still no production traffic

**Exit Criteria:** All 10 acceptance criteria pass. LiteLLM is operational and monitored, but not yet serving production traffic.

**Note:** All configuration persists in database. No config files needed.

### 10.3 Phase 3: WebUI Canary (Day 3-4)

**Goal:** Route small percentage of traffic through LiteLLM

**Approach:** Deploy WebUI with feature flag

**Implementation:**
```python
# In WebUI code
USE_LITELLM = os.getenv("USE_LITELLM", "false").lower() == "true"

if USE_LITELLM:
    api_base = "http://litellm.prod.happyfamily.local:4000/v1"
else:
    api_base = "http://bedrock-gateway.prod.happyfamily.local/api/v1"
```

**Tasks:**
1. ✅ Add feature flag to WebUI code
2. ✅ Deploy WebUI with flag disabled
3. ✅ Enable flag for 1 test user (set via user metadata)
4. ✅ Test manually with test user account
5. ✅ Monitor logs for both test user and production traffic
6. ✅ Gradually increase to 10% of traffic
7. ✅ Monitor error rates and latency

**Acceptance Criteria (Must Pass All):**

1. **Feature flag deployed and controllable:**
   ```bash
   # Check WebUI code has feature flag
   # From WebUI logs, verify:
   aws logs filter-pattern "USE_LITELLM" --log-group-name /ecs/WebUI-prod --max-items 1
   # Expected: Log entry showing feature flag variable
   ```

2. **Test user successfully uses LiteLLM:**
   ```bash
   # Login as test user, send chat message
   # Check LiteLLM logs for request:
   aws logs tail /ecs/LiteLLM-prod --since 5m | grep -q "chat/completions"
   # Expected: Exit code 0 (request found)
   ```

3. **Test user requests logged with correct metadata:**
   ```sql
   SELECT user_id, model, total_tokens, metadata
   FROM litellm_spend
   WHERE user_id = '<test-user-id>'
   ORDER BY created_at DESC
   LIMIT 1;
   # Expected: Row exists with test user's data
   ```

4. **Production users still using Bedrock Gateway:**
   ```bash
   # Check Bedrock Gateway logs show production traffic
   aws logs tail /ecs/BedrockGateway-prod --since 5m | grep -c "POST /api/v1"
   # Expected: > 0 (production traffic still flowing)
   ```

5. **No errors in LiteLLM logs for test traffic:**
   ```bash
   aws logs filter-pattern "ERROR" --log-group-name /ecs/LiteLLM-prod --start-time $(date -u -d '5 minutes ago' +%s)000
   # Expected: No ERROR entries related to chat completion requests
   ```

6. **Latency comparable to Bedrock Gateway:**
   ```sql
   -- LiteLLM average latency (last 5 minutes)
   SELECT AVG(EXTRACT(EPOCH FROM (ended_at - started_at))) as avg_latency_seconds
   FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '5 minutes';
   # Expected: < 3 seconds (similar to Bedrock Gateway baseline)
   ```

7. **10% traffic routing verified:**
   ```bash
   # Count requests to each service over 10 minute window
   LITELLM_COUNT=$(aws logs filter-pattern "POST /v1/chat/completions" --log-group-name /ecs/LiteLLM-prod --start-time $(date -u -d '10 minutes ago' +%s)000 | grep -c "POST")
   BEDROCK_COUNT=$(aws logs filter-pattern "POST /api/v1" --log-group-name /ecs/BedrockGateway-prod --start-time $(date -u -d '10 minutes ago' +%s)000 | grep -c "POST")
   # Expected: LITELLM_COUNT / (LITELLM_COUNT + BEDROCK_COUNT) ≈ 0.10 (±0.05)
   ```

8. **Error rate within acceptable threshold:**
   ```bash
   # Check CloudWatch metric
   aws cloudwatch get-metric-statistics \
     --namespace AWS/ECS \
     --metric-name ErrorRate \
     --dimensions Name=ServiceName,Value=LiteLLM-prod \
     --start-time $(date -u -d '1 hour ago' --iso-8601) \
     --end-time $(date -u --iso-8601) \
     --period 300 \
     --statistics Average
   # Expected: Average < 0.05 (5%)
   ```

9. **Grafana showing split traffic:**
   ```bash
   # Navigate to LiteLLM dashboard
   # "Requests per Minute" panel should show steady low traffic
   # Expected: > 0 requests/minute, < 10% of total production load
   ```

10. **Rollback procedure tested and documented:**
    ```bash
    # Verify SSM parameter exists for rollback
    aws ssm get-parameter --name /prod/webui/use-litellm
    # Expected: Parameter exists with value "true" or "false"

    # Verify rollback script/procedure documented
    # Expected: Section 12.2 rollback procedure validated
    ```

**Risk:** Medium - Limited production exposure

**Exit Criteria:** All 10 acceptance criteria pass AND no user-reported issues for 24 hours at 10% traffic.

**Rollback:** Disable feature flag via SSM parameter, force WebUI redeployment (Section 12.2)

### 10.4 Phase 4: Full Migration (Day 5-7)

**Goal:** Route all traffic through LiteLLM

**Tasks:**
1. ✅ Increase feature flag to 50% traffic
2. ✅ Monitor for 24 hours
3. ✅ If stable, increase to 100%
4. ✅ Monitor for 72 hours
5. ✅ Remove feature flag code
6. ✅ Update WebUI environment variable permanently
7. ✅ Deploy WebUI with LiteLLM as only backend

**Acceptance Criteria (Must Pass All):**

1. **100% traffic routing to LiteLLM:**
   ```bash
   # Verify Bedrock Gateway receiving no requests
   aws logs tail /ecs/BedrockGateway-prod --since 10m | grep -c "POST /api/v1"
   # Expected: 0

   # Verify LiteLLM receiving all requests
   aws logs tail /ecs/LiteLLM-prod --since 10m | grep -c "chat/completions"
   # Expected: > 0 (all production traffic)
   ```

2. **Error rate below 1%:**
   ```sql
   -- Calculate error rate from database
   SELECT
     COUNT(CASE WHEN status = 'error' THEN 1 END)::float / COUNT(*) * 100 as error_rate_percent
   FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '1 hour';
   # Expected: < 1.0
   ```

3. **Latency within SLA (p95 < 3 seconds):**
   ```sql
   SELECT PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (ended_at - started_at))) as p95_latency
   FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '1 hour';
   # Expected: < 3.0 seconds
   ```

4. **No CloudWatch alarms firing:**
   ```bash
   aws cloudwatch describe-alarms --alarm-name-prefix "LiteLLM" \
     --query 'MetricAlarms[?StateValue==`ALARM`].[AlarmName,StateValue]'
   # Expected: Empty array []
   ```

5. **WebUI environment variable updated:**
   ```bash
   aws ecs describe-task-definition --task-definition WebUI-prod \
     --query 'taskDefinition.containerDefinitions[0].environment[?name==`OPENAI_API_BASE_URL`].value' \
     --output text
   # Expected: http://litellm.prod.happyfamily.local:4000/v1
   ```

6. **Feature flag code removed from WebUI:**
   ```bash
   # Check WebUI container logs for feature flag logic
   aws logs tail /ecs/WebUI-prod --since 5m | grep -c "USE_LITELLM"
   # Expected: 0 (feature flag removed from code)
   ```

7. **All users successfully making requests:**
   ```sql
   -- Check active users in last 24 hours
   SELECT COUNT(DISTINCT user_id) as active_users
   FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '24 hours';
   # Expected: >= baseline active user count (compare to previous week)
   ```

8. **Token tracking accurate across all requests:**
   ```sql
   -- Verify no null token counts
   SELECT COUNT(*) FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '1 hour'
     AND (total_tokens IS NULL OR total_tokens = 0);
   # Expected: 0 (all requests have token counts)
   ```

9. **No user-reported issues:**
   ```bash
   # Check support channels, issue trackers
   # Manual verification: No user complaints about chat functionality
   # Expected: 0 new issues related to chat/AI responses
   ```

10. **72-hour stability confirmed:**
    ```sql
    -- After 72 hours, verify consistent performance
    SELECT
      DATE_TRUNC('day', created_at) as day,
      COUNT(*) as requests,
      AVG(EXTRACT(EPOCH FROM (ended_at - started_at))) as avg_latency,
      COUNT(CASE WHEN status = 'error' THEN 1 END)::float / COUNT(*) * 100 as error_rate
    FROM litellm_spend
    WHERE created_at > NOW() - INTERVAL '72 hours'
    GROUP BY DATE_TRUNC('day', created_at)
    ORDER BY day;
    # Expected: All days show error_rate < 1%, avg_latency < 3 seconds
    ```

**Risk:** Medium-High - Full production traffic

**Exit Criteria:** All 10 acceptance criteria pass for 72 consecutive hours with no regressions.

**Rollback:** Revert WebUI task definition to previous version (Section 12.1)

### 10.5 Phase 5: Cleanup (Day 8-14)

**Goal:** Remove Bedrock Gateway after validation period

**Tasks:**
1. ✅ Monitor production for 1 week with 100% LiteLLM traffic
2. ✅ Verify no issues or regressions
3. ✅ Stop Bedrock Gateway ECS service (set desired count to 0)
4. ✅ Monitor for 24 hours (can quickly restart if needed)
5. ✅ Delete `bedrock-gateway-service-prod` CloudFormation stack
6. ✅ Remove Bedrock Gateway IAM roles (if not used elsewhere)
7. ✅ Update documentation

**Acceptance Criteria (Must Pass All):**

1. **1 week of stable LiteLLM operation:**
   ```sql
   -- Verify 7 days of consistent performance
   SELECT
     DATE_TRUNC('day', created_at) as day,
     COUNT(*) as total_requests,
     AVG(EXTRACT(EPOCH FROM (ended_at - started_at))) as avg_latency,
     COUNT(CASE WHEN status = 'error' THEN 1 END)::float / COUNT(*) * 100 as error_rate
   FROM litellm_spend
   WHERE created_at > NOW() - INTERVAL '7 days'
   GROUP BY DATE_TRUNC('day', created_at)
   ORDER BY day;
   # Expected: All 7 days show error_rate < 1%, avg_latency < 3 seconds, requests > 0
   ```

2. **Bedrock Gateway service stopped:**
   ```bash
   aws ecs describe-services --cluster HappyFamily --services BedrockGateway-prod \
     --query 'services[0].[runningCount,desiredCount]'
   # Expected: [0, 0]
   ```

3. **No requests to Bedrock Gateway (24-hour verification):**
   ```bash
   aws logs tail /ecs/BedrockGateway-prod --since 24h | grep -c "POST /api/v1"
   # Expected: 0
   ```

4. **CloudFormation stack deleted successfully:**
   ```bash
   aws cloudformation describe-stacks --stack-name bedrock-gateway-service-prod
   # Expected: Error "Stack with id bedrock-gateway-service-prod does not exist"
   # OR
   aws cloudformation list-stacks --stack-status-filter DELETE_COMPLETE \
     --query 'StackSummaries[?StackName==`bedrock-gateway-service-prod`]'
   # Expected: Stack appears with DELETE_COMPLETE status
   ```

5. **IAM roles removed (if not used elsewhere):**
   ```bash
   aws iam get-role --role-name BedrockGateway-TaskRole-prod
   # Expected: Error "NoSuchEntity" (role deleted)

   aws iam get-role --role-name BedrockGateway-TaskExecutionRole-prod
   # Expected: Error "NoSuchEntity" (role deleted)
   ```

6. **WebUI code cleaned up:**
   ```bash
   # Verify no references to Bedrock Gateway in WebUI codebase
   # Manual check: grep -r "bedrock-gateway" in WebUI repo
   # Expected: No matches (or only comments/documentation)
   ```

7. **Documentation updated:**
   ```bash
   # Verify architecture diagrams show LiteLLM (not Bedrock Gateway)
   # Verify runbooks reference LiteLLM endpoints
   # Expected: All docs reflect new architecture
   ```

8. **Monitoring dashboards cleaned up:**
   ```bash
   # Verify Bedrock Gateway panels removed from Grafana
   curl -s -u "admin:$GRAF_PASS" "https://steadyvoice.ai/grafana/api/search?query=bedrock" \
     | jq -e 'length == 0'
   # Expected: Exit code 0 (no Bedrock Gateway dashboards)
   ```

9. **Cost savings realized:**
   ```bash
   # Verify Bedrock Gateway ECS service not incurring costs
   # Check AWS Cost Explorer for ECS service costs
   # Expected: BedrockGateway-prod service shows $0 for current month
   ```

10. **No rollback needed for 1 week:**
    ```bash
    # Manual verification: No incidents requiring Bedrock Gateway restart
    # Check incident log, support tickets
    # Expected: 0 incidents related to LiteLLM requiring rollback to Bedrock Gateway
    ```

**Risk:** Low - Full validation period completed

**Exit Criteria:** All 10 acceptance criteria pass AND 1 full week of production operation without issues.

**Final Deliverable:** LiteLLM fully operational, Bedrock Gateway completely removed, documentation updated.

---

## 11. Monitoring & Alerts

### 11.1 CloudWatch Metrics

**LiteLLM Service:**
- `AWS/ECS/CPUUtilization`
- `AWS/ECS/MemoryUtilization`
- Custom metric: `LiteLLM/RequestCount`
- Custom metric: `LiteLLM/ErrorCount`
- Custom metric: `LiteLLM/TokensProcessed`

**Prometheus Service:**
- `AWS/ECS/CPUUtilization`
- `AWS/ECS/MemoryUtilization`

**Grafana Service:**
- `AWS/ECS/CPUUtilization`
- `AWS/ECS/MemoryUtilization`
- `AWS/ELB/TargetResponseTime`
- `AWS/ELB/UnHealthyHostCount`

### 11.2 CloudWatch Alarms

**Critical Alarms (PagerDuty):**

| Alarm Name | Metric | Threshold | Duration |
|------------|--------|-----------|----------|
| LiteLLM-Service-Down | UnHealthyHostCount | >= 1 | 2 minutes |
| LiteLLM-High-Error-Rate | ErrorCount | > 5% of requests | 5 minutes |
| LiteLLM-Database-Connection-Failed | Custom | >= 1 | 1 minute |

**Warning Alarms (Slack):**

| Alarm Name | Metric | Threshold | Duration |
|------------|--------|-----------|----------|
| LiteLLM-High-CPU | CPUUtilization | > 80% | 5 minutes |
| LiteLLM-High-Memory | MemoryUtilization | > 80% | 5 minutes |
| LiteLLM-Slow-Response | ResponseTime p95 | > 3 seconds | 5 minutes |
| Prometheus-Storage-High | EFS/BurstCreditBalance | < 100 credits | 15 minutes |

### 11.3 Grafana Dashboards

**Dashboard 1: LiteLLM Overview**
- Panels:
  - Total Requests (counter)
  - Requests per Minute (rate)
  - Error Rate (percentage)
  - p50/p95/p99 Latency (gauge)
  - Tokens per Minute (rate)
  - Cost per Hour (calculated)
  - Top Users by Token Usage (table)
  - Top Models by Usage (table)

**Dashboard 2: System Health**
- Panels:
  - Service Status (up/down indicators)
  - CPU Utilization (time series)
  - Memory Utilization (time series)
  - Network I/O (time series)
  - Database Connections (gauge)
  - Error Logs (log panel)

**Dashboard 3: Business Metrics**
- Panels:
  - Daily Active Users (counter)
  - Total Tokens Processed (counter)
  - Total Cost (calculated)
  - Cost by User (table)
  - Cost by Model (pie chart)
  - Budget Alerts (stat)

### 11.4 Log Aggregation

**CloudWatch Logs Insights Queries:**

**Query 1: Error Rate**
```
fields @timestamp, @message
| filter @message like /error/i
| stats count() as error_count by bin(5m)
```

**Query 2: Slow Requests**
```
fields @timestamp, request_id, duration
| filter duration > 3000
| sort duration desc
| limit 20
```

**Query 3: Top Users by Token Usage**
```
fields @timestamp, user_id, total_tokens
| stats sum(total_tokens) as total by user_id
| sort total desc
| limit 10
```

### 11.5 Prometheus Alerts

**File:** `prometheus-alerts.yml` (stored on EFS)

```yaml
groups:
  - name: litellm_alerts
    interval: 30s
    rules:
      - alert: LiteLLMHighErrorRate
        expr: rate(litellm_request_total{status="error"}[5m]) > 0.05
        for: 5m
        labels:
          severity: critical
        annotations:
          summary: "LiteLLM error rate above 5%"
          description: "Error rate is {{ $value }}% over the last 5 minutes"

      - alert: LiteLLMSlowResponse
        expr: histogram_quantile(0.95, litellm_request_duration_seconds_bucket) > 3
        for: 5m
        labels:
          severity: warning
        annotations:
          summary: "LiteLLM p95 latency above 3 seconds"

      - alert: LiteLLMDatabaseDown
        expr: up{job="litellm"} == 0
        for: 2m
        labels:
          severity: critical
        annotations:
          summary: "LiteLLM cannot connect to database"
```

---

## 12. Rollback Procedures

### 12.1 Immediate Rollback (During Phase 3-4)

**Scenario:** Critical issue detected during WebUI migration

**Steps:**
1. **Stop WebUI Deployment:**
   ```bash
   aws ecs update-service \
     --cluster HappyFamily \
     --service WebUI-prod \
     --desired-count 0
   ```

2. **Revert WebUI Task Definition:**
   ```bash
   # Get previous task definition
   PREV_TASK_DEF=$(aws ecs describe-services \
     --cluster HappyFamily \
     --services WebUI-prod \
     --query 'services[0].deployments[1].taskDefinition' \
     --output text)

   # Update service to use previous task definition
   aws ecs update-service \
     --cluster HappyFamily \
     --service WebUI-prod \
     --task-definition $PREV_TASK_DEF \
     --desired-count 1
   ```

3. **Verify Rollback:**
   - Check WebUI logs for Bedrock Gateway connections
   - Test chat functionality
   - Monitor error rates

**Time to Rollback:** ~5 minutes

**Impact:** Brief service interruption during restart

### 12.2 Feature Flag Rollback (Phase 3)

**Scenario:** Issues with LiteLLM but not critical

**Steps:**
1. **Disable Feature Flag:**
   ```bash
   aws ssm put-parameter \
     --name /prod/webui/use-litellm \
     --value "false" \
     --overwrite
   ```

2. **Restart WebUI Tasks:**
   ```bash
   # Force new deployment to pick up parameter change
   aws ecs update-service \
     --cluster HappyFamily \
     --service WebUI-prod \
     --force-new-deployment
   ```

3. **Verify Rollback:**
   - Check logs for Bedrock Gateway traffic
   - Verify feature flag disabled in application

**Time to Rollback:** ~2 minutes

**Impact:** No service interruption (gradual rollback as tasks restart)

### 12.3 Infrastructure Rollback

**Scenario:** Need to remove LiteLLM completely

**Steps:**
1. **Ensure WebUI Reverted:** (Follow 12.1 or 12.2 first)

2. **Delete Monitoring Stack:**
   ```bash
   aws cloudformation delete-stack \
     --stack-name monitoring-services-prod
   ```

3. **Delete LiteLLM Stack:**
   ```bash
   aws cloudformation delete-stack \
     --stack-name litellm-service-prod
   ```

4. **Clean Up Database:**
   ```sql
   -- Connect to RDS
   DROP DATABASE litellm_db;
   DROP USER litellm_user;
   ```

5. **Delete EFS:**
   ```bash
   # Delete mount targets first
   aws efs describe-mount-targets \
     --file-system-id fs-xxxxx \
     --query 'MountTargets[*].MountTargetId' \
     --output text | \
     xargs -n1 aws efs delete-mount-target --mount-target-id

   # Delete file system
   aws efs delete-file-system --file-system-id fs-xxxxx
   ```

6. **Remove SSM Parameters:**
   ```bash
   aws ssm delete-parameters \
     --names \
       /prod/litellm/database-url \
       /prod/litellm/master-key \
       /prod/litellm/salt-key \
       /prod/grafana/admin-password
   ```

**Time to Rollback:** ~15-20 minutes

**Impact:** None if WebUI already reverted

### 12.4 Partial Rollback (Keep Monitoring)

**Scenario:** LiteLLM issues but want to keep Prometheus/Grafana

**Steps:**
1. **Revert WebUI:** (Follow 12.1 or 12.2)
2. **Stop LiteLLM Service:**
   ```bash
   aws ecs update-service \
     --cluster HappyFamily \
     --service LiteLLM-prod \
     --desired-count 0
   ```
3. **Keep Monitoring Stack:** Running for other services
4. **Update Prometheus Config:** Remove LiteLLM scrape target

**Time to Rollback:** ~5 minutes

**Impact:** None to production, lose LiteLLM monitoring

---

## 13. Cost Analysis

### 13.1 New Monthly Costs

**Compute (ECS Tasks on EC2):**
| Service | vCPU | Memory | Launch Type | Cost |
|---------|------|--------|-------------|------|
| LiteLLM | 0.5 | 1024 MB | EC2 | **$0*** |
| Prometheus | 0.25 | 512 MB | EC2 | **$0*** |
| Grafana | 0.25 | 512 MB | EC2 | **$0*** |
| **Subtotal** | | | | **$0** |

**\*Note:** All services use **EC2 launch type** on existing HappyFamily cluster instances. Tasks consume spare capacity on already-running EC2 instances. Only incremental cost occurs if cluster auto-scales to add instances (~$15-30/month per t3.medium instance if needed).

**Storage (EFS):**
| Resource | Size | Cost/GB | Total |
|----------|------|---------|-------|
| Prometheus Data | 3 GB | $0.30 | $0.90 |
| Grafana Data | 1 GB | $0.30 | $0.30 |
| Config Files | 0.01 GB | $0.30 | $0.01 |
| **Subtotal** | | | **$1.21** |

**Database (RDS - Additional):**
| Resource | Size | Cost |
|----------|------|------|
| Additional DB Storage | 1 GB | $0.12 |
| Marginal IOPS | - | ~$1.00 |
| **Subtotal** | | **$1.12** |

**CloudWatch Logs:**
| Service | GB/Month | Cost |
|---------|----------|------|
| LiteLLM Logs | 2 GB | $1.00 |
| Prometheus Logs | 0.5 GB | $0.25 |
| Grafana Logs | 0.5 GB | $0.25 |
| **Subtotal** | | **$1.50** |

**Data Transfer:**
| Type | GB/Month | Cost |
|------|----------|------|
| Inter-AZ (Service Discovery) | 5 GB | $0.50 |
| EFS Data Transfer | 2 GB | $0.20 |
| **Subtotal** | | **$0.70** |

**Additional AWS Service Costs:**
| Service | Cost |
|---------|------|
| ALB LCU increase (Grafana traffic) | $2.50 |
| CloudWatch Alarms (~10 alarms) | $1.00 |
| KMS (SSM parameter encryption) | $1.00 |
| **Subtotal** | **$4.50** |

**Total New Monthly Cost: ~$9.03/month**
**If cluster scales (adds 1 EC2 instance): ~$24-39/month**

### 13.2 Cost Savings

**Infrastructure Efficiency:**
- **No new ALB required:** Grafana uses existing ALB with path-based routing (`/grafana*`)
  - Savings: ~$16/month (avoided ALB fixed cost)
  - Only marginal LCU increase: ~$2-3/month for Grafana traffic
  - Same domain/certificate: `https://steadyvoice.ai/grafana`

**Potential Savings (if applicable):**
- Remove Bedrock Gateway: ~$10/month (minimal compute)
- Better Bedrock API usage optimization: $50-200/month (via token tracking)
- Reduced overage charges: Variable
- ALB consolidation (already implemented): ~$16/month saved

**Net Cost Impact: ~$9-15/month** (no cluster scaling) **or ~$25-40/month** (if 1 instance added)

**Notes:**
- EC2 launch type uses existing cluster capacity = $0 marginal compute cost
- Without ALB consolidation, would add $16/month (new ALB)
- If all services were Fargate instead of EC2, would add $29/month

**ROI Drivers:**
- Token tracking and budget enforcement
- Multi-provider flexibility (cost arbitrage)
- Reduced debugging time (observability)
- User accountability (per-user tracking)

### 13.3 Scaling Cost Projections

**At 3x Scale (3 tasks each):**
| Component | Current | At 3x | Delta |
|-----------|---------|-------|-------|
| EC2 Instances (likely +1-2 instances) | $0 | $30-60 | +$30-60 |
| Storage (EFS) | $1.21 | $5.00 | +$3.79 |
| Database | $1.12 | $3.00 | +$1.88 |
| Logs | $1.50 | $4.50 | +$3.00 |
| ALB/KMS/Alarms | $4.50 | $6.00 | +$1.50 |
| **Total** | **~$9** | **$48-78** | **+$40-70** |

**Cost Optimization Opportunities:**
- Use Fargate Spot for Prometheus (up to 70% savings)
- EFS Infrequent Access after 30 days (60% savings on old data)
- CloudWatch Logs retention policy (7 days instead of indefinite)
- Reserved capacity for EC2 instances (if scaling significantly)

---

## 14. Post-Deployment Tasks

### 14.1 Immediate Post-Launch (Week 1)

**Documentation:**
- [ ] Update architecture diagrams with LiteLLM
- [ ] Document API endpoint changes
- [ ] Create runbook for common issues
- [ ] Update disaster recovery procedures

**Monitoring:**
- [ ] Set up daily cost reports
- [ ] Configure alerting channels (Slack, PagerDuty)
- [ ] Create custom CloudWatch dashboards
- [ ] Set up log retention policies

**Access Management:**
- [ ] Create virtual keys for different services
- [ ] Set up team-based access (if multiple teams)
- [ ] Document key management procedures
- [ ] Configure key rotation policy

**Optimization:**
- [ ] Review auto-scaling thresholds
- [ ] Analyze token usage patterns
- [ ] Optimize model routing rules
- [ ] Tune rate limits based on actual usage

### 14.2 Short-Term (Month 1)

**Feature Enablement:**
- [ ] Set up budget alerts for users
- [ ] Configure rate limiting policies
- [ ] Enable additional LiteLLM features (caching, fallbacks)
- [ ] Add more models (OpenAI, Anthropic direct)

**Security:**
- [ ] Implement Grafana SSO with Cognito
- [ ] Set up API key expiration policies
- [ ] Enable audit logging
- [ ] Review IAM permissions (least privilege)

**Performance:**
- [ ] Run load testing at production scale
- [ ] Optimize database queries
- [ ] Implement connection pooling tuning
- [ ] Review and optimize Prometheus retention

**Observability:**
- [ ] Create business metrics dashboards
- [ ] Set up cost attribution reports
- [ ] Configure anomaly detection
- [ ] Implement distributed tracing (optional)

### 14.3 Long-Term (Quarter 1)

**Advanced Features:**
- [ ] Multi-provider routing (fallbacks, load balancing)
- [ ] Implement prompt caching
- [ ] Set up A/B testing for models
- [ ] Create custom guardrails

**Integration:**
- [ ] Integrate with existing observability tools
- [ ] Set up cost center chargeback
- [ ] Create self-service portal for key management
- [ ] Implement webhook notifications

**Disaster Recovery:**
- [ ] Test RDS failover with LiteLLM
- [ ] Implement multi-region deployment (if needed)
- [ ] Create automated backup/restore procedures
- [ ] Document and test full recovery procedure

**Continuous Improvement:**
- [ ] Quarterly cost review and optimization
- [ ] Review and update rate limits
- [ ] Model performance analysis
- [ ] User feedback and feature requests

---

## Appendices

### Appendix A: CloudFormation Template Checklist

**litellm-service-prod.yaml:**
- [ ] Parameters defined
- [ ] Security groups configured
- [ ] Task definition with proper resource allocation
- [ ] IAM roles with least privilege
- [ ] Service discovery configured
- [ ] Auto-scaling policies
- [ ] CloudWatch alarms
- [ ] Log groups with retention
- [ ] Outputs for cross-stack references

**monitoring-services-prod.yaml:**
- [ ] EFS file system and access points
- [ ] Prometheus task definition and service
- [ ] Grafana task definition and service
- [ ] Target group for Grafana
- [ ] ALB listener rule for Grafana
- [ ] Security groups for all components
- [ ] Service discovery for Prometheus
- [ ] Log groups with retention
- [ ] Outputs for monitoring endpoints

### Appendix B: Required Secrets

**Generate and store before deployment:**

```bash
# LiteLLM Master Key
LITELLM_MASTER_KEY="sk-$(openssl rand -hex 32)"
aws ssm put-parameter \
  --name /prod/litellm/master-key \
  --value "$LITELLM_MASTER_KEY" \
  --type SecureString \
  --description "LiteLLM master API key"

# LiteLLM Salt Key (for encrypting stored API keys)
LITELLM_SALT_KEY="$(openssl rand -hex 32)"
aws ssm put-parameter \
  --name /prod/litellm/salt-key \
  --value "$LITELLM_SALT_KEY" \
  --type SecureString \
  --description "LiteLLM encryption salt key"

# Database URL (after DB setup)
DB_PASSWORD="<generated-password>"
DB_ENDPOINT="<rds-endpoint>"
DATABASE_URL="postgresql://litellm_user:${DB_PASSWORD}@${DB_ENDPOINT}:5432/litellm_db"
aws ssm put-parameter \
  --name /prod/litellm/database-url \
  --value "$DATABASE_URL" \
  --type SecureString \
  --description "LiteLLM database connection string"

# Grafana Admin Password
GRAFANA_PASSWORD="$(openssl rand -base64 24)"
aws ssm put-parameter \
  --name /prod/grafana/admin-password \
  --value "$GRAFANA_PASSWORD" \
  --type SecureString \
  --description "Grafana admin password"
```

### Appendix C: Useful Commands

**Check LiteLLM Status:**
```bash
# ECS service status
aws ecs describe-services \
  --cluster HappyFamily \
  --services LiteLLM-prod

# Task health
aws ecs list-tasks \
  --cluster HappyFamily \
  --service-name LiteLLM-prod

# Recent logs
aws logs tail /ecs/LiteLLM-prod --follow
```

**Database Operations:**
```bash
# Connect to database (via bastion)
psql -h <rds-endpoint> -U litellm_user -d litellm_db

# Check recent requests
SELECT user_id, model, total_tokens, spend, startTime
FROM litellm_spend
ORDER BY startTime DESC
LIMIT 10;

# Token usage by user
SELECT user_id, COUNT(*) as requests, SUM(total_tokens) as total_tokens
FROM litellm_spend
WHERE startTime > NOW() - INTERVAL '24 hours'
GROUP BY user_id
ORDER BY total_tokens DESC;
```

**Monitoring Commands:**
```bash
# Prometheus metrics
curl http://prometheus.prod.happyfamily.local:9090/api/v1/query \
  -G --data-urlencode 'query=up{job="litellm"}'

# LiteLLM metrics
curl http://litellm.prod.happyfamily.local:4000/metrics

# Grafana health
curl https://steadyvoice.ai/grafana/api/health
```

### Appendix D: Troubleshooting Guide

**Issue: LiteLLM service won't start**
- Check: Database connection (can task reach RDS?)
- Check: SSM parameters exist and are readable
- Check: Security group allows outbound to RDS
- Check: Database user has correct permissions
- Logs: `aws logs tail /ecs/LiteLLM-prod`

**Issue: Requests failing with 500 errors**
- Check: Bedrock API permissions (IAM role)
- Check: Database connection pool not exhausted
- Check: CloudWatch logs for stack traces
- Check: Model names exist in database (configured via Web UI)

**Issue: Grafana not accessible**
- Check: Target group health
- Check: ALB listener rule priority
- Check: Security group allows ALB → Grafana
- Check: Grafana container running

**Issue: No metrics in Prometheus**
- Check: Prometheus can reach LiteLLM (service discovery)
- Check: LiteLLM metrics endpoint returning data
- Check: Prometheus config has correct target
- Check: Network connectivity (security groups)

**Issue: High database connection count**
- Check: Connection pool settings
- Check: Number of LiteLLM tasks
- Action: Increase `database_connection_pool_limit`
- Action: Scale down if over-provisioned

---

## Sign-Off

**Prepared By:** Claude Code
**Date:** 2025-01-XX
**Version:** 1.0
**Status:** Ready for Review

**Approvals Required:**
- [ ] Technical Lead - Infrastructure
- [ ] Product Owner - WebUI
- [ ] DevOps Lead
- [ ] Security Review

**Next Steps:**
1. Review and approval of this specification
2. Create epic and tickets in project management tool
3. Assign owners to each phase
4. Schedule kickoff meeting
5. Begin Phase 1 implementation

---

**Questions or Concerns:**
Contact: DevOps team or file issue in `happyfamily-infra` repository
