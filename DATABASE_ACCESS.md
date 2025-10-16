# Database Access Guide

This document provides step-by-step instructions for connecting to the HappyFamily production PostgreSQL database through a bastion host.

## Database Details
- **RDS Instance**: `webui-db` 
- **Endpoint**: `webui-db.cde2c2ywwdk2.us-west-2.rds.amazonaws.com`
- **Port**: `5432`
- **Engine**: PostgreSQL 16.8
- **Database**: `webui_db`
- **Username**: `webui_admin`
- **Password**: Stored in SSM parameter `/prod/webui/database-url`

## Infrastructure Components
- **Bastion Instance ID**: `i-0c6c7feab6164f78b`
- **Bastion Name**: `webui-db-bastion`
- **SSH Key**: `ec2-connection-test` (stored in 1Password SSH agent)
- **AWS Profile**: `happyfamily`
- **Region**: `us-west-2`

## Setup Process

### 1. Start Bastion Instance
```bash
# Set AWS profile
export AWS_PROFILE=happyfamily

# Start the bastion instance (if stopped)
aws ec2 start-instances --instance-ids i-0c6c7feab6164f78b --region us-west-2

# Wait for instance to be running and get public IP
aws ec2 describe-instances --instance-ids i-0c6c7feab6164f78b --region us-west-2 --query 'Reservations[0].Instances[0].{State:State.Name,PublicIP:PublicIpAddress}'
```

### 2. Establish SSH Tunnel
```bash
# Create SSH tunnel (runs in background)
# Replace {PUBLIC_IP} with the bastion's public IP from step 1
ssh -N -L 5432:webui-db.cde2c2ywwdk2.us-west-2.rds.amazonaws.com:5432 \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    ec2-user@{PUBLIC_IP} &
```

### 3. Connect to Database
```bash
# Get database password from SSM (if needed)
aws ssm get-parameter --name "/prod/webui/database-url" --with-decryption --region us-west-2 --query 'Parameter.Value' --output text

# Connect via psql through tunnel
PGPASSWORD=UTGNfPGNHE9nKmw psql -h localhost -U webui_admin -d webui_db

# Test connection
PGPASSWORD=UTGNfPGNHE9nKmw psql -h localhost -U webui_admin -d webui_db -c "SELECT version();"
```

## Database Schema
The database contains 24 tables including:
- `user` - User accounts and profiles
- `chat` - Chat sessions and conversations  
- `message` - Individual chat messages
- `auth` - Authentication data
- `config` - Application configuration
- `feedback` - User feedback
- `memory` - Chat memory/context
- And more...

## Cleanup Process

### 4. Kill SSH Tunnel
```bash
# Find and kill the SSH tunnel process
ps aux | grep "ssh.*5432.*webui-db" | grep -v grep
kill {PID}
```

### 5. Stop Bastion Instance (Important!)
```bash
# Stop the bastion to avoid unnecessary charges
aws ec2 stop-instances --instance-ids i-0c6c7feab6164f78b --region us-west-2

# Verify it's stopped
aws ec2 describe-instances --instance-ids i-0c6c7feab6164f78b --region us-west-2 --query 'Reservations[0].Instances[0].State.Name'
```

## Automated Script
For convenience, you can use this automated setup:

```bash
#!/bin/bash
# setup-db-access.sh

export AWS_PROFILE=happyfamily
BASTION_ID="i-0c6c7feab6164f78b"
DB_PASSWORD="UTGNfPGNHE9nKmw"

echo "Starting bastion instance..."
aws ec2 start-instances --instance-ids $BASTION_ID --region us-west-2

echo "Waiting for instance to be running..."
aws ec2 wait instance-running --instance-ids $BASTION_ID --region us-west-2

echo "Getting public IP..."
PUBLIC_IP=$(aws ec2 describe-instances --instance-ids $BASTION_ID --region us-west-2 --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)

echo "Public IP: $PUBLIC_IP"
echo "Establishing SSH tunnel..."
ssh -N -L 5432:webui-db.cde2c2ywwdk2.us-west-2.rds.amazonaws.com:5432 \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    ec2-user@$PUBLIC_IP &

TUNNEL_PID=$!
echo "SSH tunnel PID: $TUNNEL_PID"

echo "Waiting for tunnel to establish..."
sleep 5

echo "Testing database connection..."
PGPASSWORD=$DB_PASSWORD psql -h localhost -U webui_admin -d webui_db -c "SELECT 'Database connection successful!' as status;"

echo ""
echo "Database is ready! Use the following to connect:"
echo "PGPASSWORD=$DB_PASSWORD psql -h localhost -U webui_admin -d webui_db"
echo ""
echo "IMPORTANT: Don't forget to clean up when done:"
echo "1. Kill tunnel: kill $TUNNEL_PID"
echo "2. Stop bastion: aws ec2 stop-instances --instance-ids $BASTION_ID --region us-west-2"
```

## Security Notes
- The bastion instance should always be stopped when not in use to minimize security exposure and costs
- The database password is stored securely in AWS SSM Parameter Store
- SSH keys are managed through 1Password's SSH agent
- The tunnel uses localhost binding for security

## Troubleshooting
- If SSH tunnel fails, verify the bastion is running and has a public IP
- If host key verification fails, use the `-o StrictHostKeyChecking=no` option
- If 1Password SSH agent isn't working, ensure it's enabled and the key is available
- If database connection fails, verify the tunnel is established: `netstat -an | grep 5432`