# MCP Integration for HappyFamily Ecosystem

This document explains how to use the Model Context Protocol (MCP) server to connect your HappyFamily service codebases with AI assistants for comprehensive code reviews, ecosystem analysis, and deployment assistance.

## Overview

The HappyFamily MCP server provides AI assistants with tools to:
- Query AWS infrastructure and configuration
- Search and analyze code across all repositories
- Validate deployment readiness
- Generate deployment configurations
- Monitor service health and dependencies

## Setup Instructions

### 1. Install and Build MCP Server

```bash
cd /Users/kit/Code/happyfamily/happyfamily-infra/mcp-server
npm install
npm run build
```

### 2. Configure Claude Desktop

Add the following to your Claude Desktop configuration file:

**macOS**: `~/Library/Application Support/Claude/claude_desktop_config.json`
**Windows**: `%APPDATA%/Claude/claude_desktop_config.json`

```json
{
  "mcpServers": {
    "happyfamily-infrastructure": {
      "command": "node",
      "args": ["./dist/index.js"],
      "cwd": "/Users/kit/Code/happyfamily/happyfamily-infra/mcp-server",
      "env": {
        "AWS_PROFILE": "happyfamily",
        "AWS_REGION": "us-west-2"
      }
    }
  }
}
```

### 3. Restart Claude Desktop

After adding the configuration, restart Claude Desktop to load the MCP server.

### 4. Verify Connection

In Claude Desktop, you should see the MCP server connected. You can test it by asking:

```
"Can you show me the current infrastructure overview for the HappyFamily ecosystem?"
```

## Use Cases

### Code Reviews

**Review Infrastructure Changes:**
```
"I'm reviewing a pull request that adds new Redis configuration. Can you:
1. Show me how Redis is currently used across all our repositories
2. Check if the new configuration is consistent with our patterns
3. Validate that the infrastructure is ready for this change"
```

**API Contract Reviews:**
```
"Before I approve this API change, can you:
1. Find all places where this API endpoint is used
2. Check if similar endpoints follow the same pattern
3. Analyze the impact on our frontend and mobile apps"
```

**Security Reviews:**
```
"For this security-related change, please:
1. Show me the current network topology and security groups
2. Find all credential usage patterns in our codebase
3. Verify that service endpoints are properly secured"
```

### Ecosystem Understanding

**Onboarding New Developers:**
```
"Can you help me understand the HappyFamily architecture by:
1. Providing an overview of all AWS infrastructure
2. Showing me how services connect to each other
3. Generating a development environment configuration"
```

**Architecture Documentation:**
```
"Please generate current architecture documentation by:
1. Mapping all service dependencies
2. Documenting all service endpoints and APIs
3. Showing the deployment pipeline and dependencies"
```

### Deployment Assistance

**Pre-deployment Validation:**
```
"Before deploying the new user service, can you:
1. Validate that all infrastructure prerequisites are met
2. Generate the deployment configuration
3. Check for any configuration drift in our infrastructure"
```

**Troubleshooting Deployment Issues:**
```
"Our service deployment failed. Can you help by:
1. Checking the current deployment status and recent events
2. Validating that all service dependencies are healthy
3. Analyzing if there are any network connectivity issues"
```

### Cross-Service Development

**Feature Development:**
```
"I'm adding a new feature that uses Redis caching. Can you:
1. Show me existing Redis usage patterns in our codebase
2. Verify the Redis infrastructure is properly configured
3. Generate the environment variables I need for development"
```

**API Integration:**
```
"I need to integrate with our user authentication service. Can you:
1. Find all existing Cognito integrations in our codebase
2. Show me the current Cognito configuration
3. Provide examples of how other services handle authentication"
```

## Available Tool Categories

### Infrastructure Tools
- `get_stack_info` - CloudFormation stack details
- `get_infrastructure_overview` - Complete AWS resource overview
- `get_service_parameters` - Parameter Store configuration
- `get_network_topology` - VPC and security group analysis
- `get_ecs_services_status` - ECS service monitoring

### Service Discovery Tools
- `discover_service_endpoints` - Find all service endpoints
- `get_environment_config` - Generate environment configurations
- `check_service_health` - Verify service availability
- `get_service_dependencies` - Map service relationships

### Cross-Repository Tools
- `search_across_repos` - Search code across all repositories
- `analyze_code_architecture` - Analyze architectural patterns
- `find_service_usage` - Find infrastructure service usage
- `compare_configurations` - Compare configs across repos
- `get_repo_status` - Git status across repositories

### Deployment Tools
- `validate_deployment_readiness` - Check deployment prerequisites
- `generate_deployment_config` - Create deployment configurations
- `check_infrastructure_drift` - Detect configuration drift
- `analyze_deployment_dependencies` - Understand deployment order

## Best Practices

### For Code Reviews

1. **Always check cross-service impact**: Use `search_across_repos` to find all usages of modified code
2. **Validate infrastructure readiness**: Use `validate_deployment_readiness` before approving infrastructure changes
3. **Check consistency**: Use `compare_configurations` to ensure changes follow established patterns
4. **Verify dependencies**: Use `analyze_deployment_dependencies` to understand change impact

### For Development

1. **Start with discovery**: Use `discover_service_endpoints` to understand available services
2. **Follow existing patterns**: Use `find_service_usage` to see how others have implemented similar features
3. **Validate early**: Use `check_service_health` to ensure dependencies are available
4. **Generate configs automatically**: Use `generate_deployment_config` for consistent deployment setup

### For Troubleshooting

1. **Check overall health first**: Use `check_service_health` to identify failing services
2. **Analyze network connectivity**: Use `get_network_topology` to understand network setup
3. **Review recent changes**: Use `get_repo_status` to see recent commits that might have caused issues
4. **Check infrastructure state**: Use `check_infrastructure_drift` to identify configuration problems

## Security Considerations

- The MCP server uses your configured AWS profile (`happyfamily`)
- No credentials are stored in the codebase or transmitted to AI services
- Repository access is limited to your local filesystem
- All AWS operations follow least-privilege access patterns

## Troubleshooting

### MCP Server Not Connecting

1. Verify Claude Desktop configuration file syntax
2. Check that the `cwd` path exists and contains built files
3. Ensure AWS credentials are properly configured
4. Restart Claude Desktop after configuration changes

### AWS Permission Errors

1. Verify the `happyfamily` AWS profile is configured
2. Check that the profile has necessary permissions for CloudFormation, ECS, SSM
3. Test AWS access with: `aws sts get-caller-identity --profile happyfamily`

### Repository Access Issues

1. Check that repository paths in the configuration are correct
2. Ensure you have read access to all configured repositories
3. Verify that repositories exist at the specified paths

## Advanced Usage

### Custom Repository Locations

If your repositories are in different locations, update the `repoMapping` in `src/tools/cross-repo.ts`:

```typescript
this.repoMapping = {
  'infrastructure': '/your/path/to/happyfamily-infra',
  'backend': '/your/path/to/happyfamily-backend',
  // ... other repos
};
```

### Adding New Tools

1. Create a new tool class in `src/tools/`
2. Implement the required interface methods
3. Register the tool in `src/index.ts`
4. Rebuild the server: `npm run build`

### Environment-Specific Configuration

You can create environment-specific MCP configurations by duplicating the server configuration with different environment variables:

```json
{
  "mcpServers": {
    "happyfamily-prod": {
      "command": "node",
      "args": ["./dist/index.js"],
      "cwd": "/path/to/mcp-server",
      "env": {
        "AWS_PROFILE": "happyfamily-prod",
        "AWS_REGION": "us-west-2"
      }
    },
    "happyfamily-staging": {
      "command": "node",
      "args": ["./dist/index.js"],
      "cwd": "/path/to/mcp-server",
      "env": {
        "AWS_PROFILE": "happyfamily-staging",
        "AWS_REGION": "us-west-2"
      }
    }
  }
}
```

This setup enables comprehensive AI-assisted development, code review, and deployment management for your entire HappyFamily ecosystem.