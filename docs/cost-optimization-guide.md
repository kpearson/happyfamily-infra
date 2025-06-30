# Cost Optimization Guide for Usage Tracking Infrastructure

## Overview
This infrastructure is designed to minimize costs while providing reliable token usage tracking. The configuration prioritizes free tier resources and cost-effective settings.

## Current Cost Optimizations

### Redis (ElastiCache)
- **Instance Type**: `cache.t3.micro` 
  - ✅ **Free Tier Eligible**: 750 hours/month for first 12 months
  - ✅ **Single Node**: No Multi-AZ for cost savings
  - ✅ **Minimal Snapshots**: 1-day retention only
  - ✅ **No Encryption**: Reduces overhead and cost

### TimeStream
- **Memory Store**: 24 hours (minimal for cost)
- **Magnetic Store**: 90 days as requested (balances cost vs. data needs)
- **Free Tier Benefits**:
  - ✅ 1GB memory store writes (free)
  - ✅ 1GB magnetic store writes (free)
  - ✅ 1GB scan data (free)

### Monitoring & Budgets
- **Budget Alert**: $20/month for both dev and prod
- **Custom Namespaces**: Separate metrics for granular cost tracking
- **Cost Allocation Tags**: Detailed tagging for cost visibility

## Monthly Cost Estimates (After Free Tier)

### Development Environment
| Service | Resource | Est. Monthly Cost |
|---------|----------|-------------------|
| Redis | t3.micro single node | ~$11.20 |
| TimeStream | Basic usage | ~$5-15 |
| CloudWatch | Custom metrics | ~$1-3 |
| **Total** | | **~$17-29** |

### Production Environment
| Service | Resource | Est. Monthly Cost |
|---------|----------|-------------------|
| Redis | t3.micro single node | ~$11.20 |
| TimeStream | Higher usage | ~$10-25 |
| CloudWatch | Custom metrics | ~$2-5 |
| **Total** | | **~$23-41** |

## Cost Monitoring

### Automated Alerts
1. **Budget Alerts**: Email notifications at 80% and 100% of $20
2. **Usage Quotas**: Parameter Store limits prevent runaway costs
3. **Custom Metrics**: Track usage in HappyFamily namespaces

### Cost Allocation Tags
All resources tagged with:
- `Environment`: dev/prod
- `Component`: usage-tracking  
- `Service`: redis/timestream/lambda
- `Name`: {service-type}-{environment}
- `CostCenter`: infrastructure

## Scaling Recommendations

### When to Upgrade

#### Redis Scaling Path
1. **Current**: t3.micro (512MB RAM, 2 vCPUs)
2. **Next**: t3.small (2GB RAM, 2 vCPUs) - ~$22/month
3. **Performance**: r6g.large (16GB RAM, 2 vCPUs) - ~$110/month

#### TimeStream Scaling
1. **Monitor**: Write requests per hour via quotas
2. **Optimize**: Batch writes to reduce costs
3. **Adjust**: Retention periods based on actual needs

### Upgrade Triggers
- **Redis**: Memory usage > 80% consistently
- **TimeStream**: Approaching write quotas (1000/hour)
- **Budget**: Exceeding $20/month threshold

## Free Tier Optimization

### Maximizing Free Tier Benefits
1. **ElastiCache**: 750 hours = ~31 days of continuous running
2. **TimeStream**: Stay under 1GB writes per month
3. **Parameter Store**: Standard parameters are free
4. **CloudWatch**: Basic metrics included

### Free Tier Monitoring
- Monitor usage via AWS Cost Explorer
- Set up billing alerts at $1, $5, $10, $20
- Track free tier usage in AWS Free Tier dashboard

## Best Practices

### Development
- Use shared dev environment to maximize free tier usage
- Test with minimal data retention (reduce to 30 days if possible)
- Batch operations to reduce API calls

### Production
- Monitor actual usage patterns before scaling
- Consider spot instances for non-critical processing
- Use Parameter Store for configuration (avoid hardcoding limits)

### Blue/Green Deployments
- Cleanup inactive stacks promptly to avoid double costs
- Use the blue-green script to automate cleanup
- Monitor both stacks during transition periods

## Troubleshooting High Costs

### Common Cost Drivers
1. **TimeStream Write Volume**: High frequency writes
2. **CloudWatch Custom Metrics**: Too many custom metrics
3. **Data Transfer**: Cross-AZ or internet data transfer
4. **Forgotten Resources**: Orphaned stacks or resources

### Cost Investigation Steps
1. Check AWS Cost Explorer for service breakdown
2. Review CloudWatch metrics for usage patterns
3. Verify budget alerts are working
4. Check for unexpected resource creation

### Emergency Cost Controls
1. Temporarily reduce TimeStream retention
2. Scale down Redis to smaller instance
3. Pause non-essential monitoring
4. Contact AWS Support for billing questions

## Contact & Support
- Budget alerts send to: `{environment}-alerts@happyfamily.com`
- Cost optimization questions: Review this guide first
- Infrastructure changes: Use blue/green deployment strategy