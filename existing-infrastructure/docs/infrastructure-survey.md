# Existing AWS Infrastructure Survey

## Account Information
- Account ID: 209479305950
- Region: us-west-2

## VPC Infrastructure

### Main VPC: webui-vpc
- VPC ID: vpc-00117ef53e7493b75
- CIDR Block: 10.0.0.0/24
- Purpose: Hosts the OpenWebUI and Bedrock Gateway services

### Subnet Layout
The VPC uses a multi-AZ design with specialized subnets:

| Subnet ID | Name | CIDR | AZ | Type |
|-----------|------|------|----|----|
| subnet-051482f51f9bb8fd8 | webui-app-subnet-2a | 10.0.0.0/28 | us-west-2a | App |
| subnet-0ccc6af110bc4af1a | webui-app-subnet-2b | 10.0.0.16/28 | us-west-2b | App |
| subnet-0708c820ee8b3a7a7 | webui-bedrock-gateway-subnet-2a | 10.0.0.32/28 | us-west-2a | Bedrock Gateway |
| subnet-038d26390f61299d1 | webui-bedrock-gateway-subnet-2b | 10.0.0.48/28 | us-west-2b | Bedrock Gateway |
| subnet-0b1e60ee50098ff42 | webui-public-subnet-2a | 10.0.0.64/28 | us-west-2a | Public |
| subnet-0300fdc50d886fe77 | webui-public-subnet-2b | 10.0.0.80/28 | us-west-2b | Public |
| subnet-048b44df6f9ddf34a | webui-data-subnet-2a | 10.0.0.96/28 | us-west-2a | Data |
| subnet-09dc83d5ac89fe87f | webui-data-subnet-2b | 10.0.0.112/28 | us-west-2b | Data |

## ECS Infrastructure

### Cluster
- Name: CoparentAIDeploymentCluster
- ARN: arn:aws:ecs:us-west-2:209479305950:cluster/CoparentAIDeploymentCluster
- Running Tasks: 2
- Active Services: 2

### Services
1. **OpenWebUI Service**
   - ARN: arn:aws:ecs:us-west-2:209479305950:service/CoparentAIDeploymentCluster/coparentai-openwebui-service
   
2. **Bedrock Access Gateway Service**
   - ARN: arn:aws:ecs:us-west-2:209479305950:service/CoparentAIDeploymentCluster/coparentai-bedrock-access-gateway-service

## Security Groups

| Security Group ID | Name | Purpose |
|------------------|------|---------|
| sg-03eb95f60198f56d4 | coparentai-OpenWebUI-EFS-sg | Allow NFS traffic (port 2049) from OpenWebUI containers |
| sg-0830dfd1d31860af5 | coparentai-OpenWebUI-ALB-sg | Allow access on 8080 from specific IP addresses |
| sg-0e61f0e5bbb80db41 | coparentai-OpenWebUI-Container-sg | Allow access on 8080 from ALB |
| sg-043848c98935f6580 | coparentai-BedrockAccessGateway-Container-sg | Allow HTTP (port 80) from OpenWebUI containers |
| sg-0fb9a36de67e382e4 | open-webui-rds-sg | RDS security group |
| sg-0d35a0c3146ab2ae0 | webui-bastion-sg | Bastion host security group |

## Key Infrastructure Components for Integration

### For TimeStream and Redis Integration:
1. **VPC**: vpc-00117ef53e7493b75 (webui-vpc)
2. **Private Subnets for Redis**: 
   - Data subnets would be ideal: subnet-048b44df6f9ddf34a, subnet-09dc83d5ac89fe87f
3. **Security Groups to Reference**:
   - OpenWebUI Container: sg-0e61f0e5bbb80db41
   - Bedrock Gateway Container: sg-043848c98935f6580
4. **ECS Cluster**: CoparentAIDeploymentCluster (for potential Lambda deployment)