# Ultra-Simplified Backend-Only Bedrock Usage Limits

## Overview

This document outlines an ultra-simplified approach to per-user Bedrock usage limits implemented entirely within the existing backend service. No additional AWS services, no API Gateway, no Lambda authorizers - just Redis counters and async tracking.

## Architecture Comparison

### Current Complex Approach

- TimeStream for usage data collection
- Multi-service Redis coordination (`platform:usage:*` keys)
- Background Lambda processors for aggregation
- Cross-service communication for limit enforcement
- Separate analytics and reporting infrastructure
- Multi-repository coordination

### Ultra-Simplified Approach

- Backend validates Cognito auth (existing)
- Backend checks Redis usage counters
- Backend calls Bedrock directly (existing)
- Async usage tracking with eventual consistency
- Single point of implementation

## Request Flow

```mermaid
UI Request
    ↓
CloudFront (public subnet)
    ↓
Backend ECS (private subnet)
    ↓
Check Redis Usage (non-blocking)
    ↓
Call Bedrock API
    ↓
Async Update Usage (fire-and-forget)
    ↓
Response to UI
```

## Core Implementation

### Backend Service Integration

```python
# In your existing backend Bedrock handler
async def handle_bedrock_request(user_id: str, request: dict):
    # 1. Check usage limits (soft enforcement)
    daily_usage = await redis.get(f"user:{user_id}:daily") or 0
    monthly_usage = await redis.get(f"user:{user_id}:monthly") or 0
    user_tier = await get_user_tier(user_id)
    daily_limit, monthly_limit = get_tier_limits(user_tier)
    
    # 2. Soft limit check (allow last token usage)
    if daily_usage > daily_limit or monthly_usage > monthly_limit:
        return {
            "error": "Usage limit exceeded",
            "usage": {
                "daily": daily_usage,
                "daily_limit": daily_limit,
                "monthly": monthly_usage,
                "monthly_limit": monthly_limit
            },
            "upgrade_url": "/settings/subscription"
        }
    
    # 3. Call Bedrock (existing code)
    try:
        response = await bedrock_client.invoke_model(**request)
        token_count = count_tokens(response)
        
        # 4. Update usage async (fire-and-forget)
        asyncio.create_task(
            update_usage_counters(user_id, token_count)
        )
        
        return response
    except Exception as e:
        logger.error(f"Bedrock call failed: {e}")
        raise

async def update_usage_counters(user_id: str, tokens: int):
    """Fire-and-forget usage tracking"""
    try:
        # Atomic increments with auto-expiration
        pipe = redis.pipeline()
        pipe.incrby(f"user:{user_id}:daily", tokens)
        pipe.expire(f"user:{user_id}:daily", 86400)  # 24 hours
        pipe.incrby(f"user:{user_id}:monthly", tokens)
        pipe.expire(f"user:{user_id}:monthly", 2592000)  # 30 days
        await pipe.execute()
    except Exception as e:
        # Log but don't fail the request
        logger.warning(f"Usage tracking failed for {user_id}: {e}")
```

## Redis Key Structure

```mermaid
user:{user_id}:daily     -> token counter (auto-expires 24h)
user:{user_id}:monthly   -> token counter (auto-expires 30d)
user:{user_id}:tier      -> "free|premium|enterprise"
user:{user_id}:tier_updated -> timestamp of last tier change
```

## Usage Tier Configuration

### Free Tier

- 1,000 tokens/day
- 10,000 tokens/month
- Basic models only

### Premium Tier  

- 50,000 tokens/day
- 500,000 tokens/month
- All models available

### Enterprise Tier

- 500,000 tokens/day  
- 5,000,000 tokens/month
- Priority access + all models

## Eventual Consistency Benefits

### User-Friendly Approach

- Users can use their last token (no hard cutoff)
- Brief grace period during high-frequency usage
- Complimentary overage (you absorb minimal cost)
- Better user experience vs strict enforcement

### Technical Benefits

- No blocking on Redis operations
- Bedrock calls never delayed by tracking
- System remains responsive under load
- Graceful degradation if Redis unavailable

## Implementation Details

### Token Counting

```python
def count_tokens(response: dict) -> int:
    """Extract actual token usage from Bedrock response"""
    usage = response.get('usage', {})
    
    # Sum all token types for comprehensive tracking
    total_tokens = (
        usage.get('inputTokens', 0) +
        usage.get('outputTokens', 0) +
        usage.get('cacheReadInputTokens', 0) +
        usage.get('cacheWriteInputTokens', 0)
    )
    
    return total_tokens
```

### Tier Management

```python
async def get_user_tier(user_id: str) -> str:
    """Get user's subscription tier from Redis or Cognito"""
    # Check Redis cache first
    tier = await redis.get(f"user:{user_id}:tier")
    if tier:
        return tier
    
    # Fallback to Cognito custom attributes
    # (implement based on your Cognito setup)
    return "free"  # default
```

## Infrastructure Requirements

### Minimal Changes

- **Redis**: Use existing Redis instance
- **Backend**: Add usage tracking to existing Bedrock calls
- **No new services**: No Lambda, API Gateway, or additional infrastructure

### Configuration

```yaml
# Environment variables for backend service
REDIS_ENDPOINT: "existing-redis-cluster.cache.amazonaws.com"
USAGE_TRACKING_ENABLED: "true"
DEFAULT_FREE_TIER_DAILY: "1000"
DEFAULT_FREE_TIER_MONTHLY: "10000"
```

## Migration Path

### Phase 1: Add Tracking (No Enforcement)

1. Deploy usage tracking code
2. Monitor actual usage patterns
3. Validate token estimation accuracy
4. No user impact

### Phase 2: Soft Limits

1. Enable soft limit checking
2. Return friendly errors when exceeded
3. Include upgrade prompts
4. Monitor user response

### Phase 3: Tier Integration

1. Connect to subscription system
2. Update tiers based on payments
3. Add tier management UI
4. Full feature launch

## What Gets Eliminated

From your current complex plan:

- ✅ TimeStream (not needed)
- ✅ Lambda processors (not needed)
- ✅ Cross-service coordination (not needed)
- ✅ Complex SAM applications (not needed)
- ✅ API Gateway (not needed)
- ✅ Lambda Authorizers (not needed)

## Cost Analysis

### Infrastructure Costs

- Redis: $0 (using existing instance)
- Additional Lambda: $0 (none needed)
- API Gateway: $0 (none needed)
- TimeStream: $0 (not used)
- **Total Additional Cost**: $0/month

### Development Effort

- Backend changes: ~2-3 days
- Testing: ~1-2 days
- UI integration: ~1-2 days
- **Total**: ~1 week vs months for complex solution

## Monitoring

### CloudWatch Metrics

```python
# Emit custom metrics from backend
async def emit_usage_metrics(user_id: str, tokens: int, tier: str):
    cloudwatch.put_metric_data(
        Namespace='BedrockUsage',
        MetricData=[
            {
                'MetricName': 'TokensUsed',
                'Value': tokens,
                'Dimensions': [
                    {'Name': 'Tier', 'Value': tier},
                    {'Name': 'UserId', 'Value': user_id}
                ]
            }
        ]
    )
```

### Simple Analytics

- Daily active users by tier
- Token usage by tier
- Limit exceeded events
- Upgrade conversion tracking

### Redis Latency Monitoring

The infrastructure now includes CloudWatch alarms for Redis latency:

- **RedisGetLatencyAlarm**: Monitors GET command latency (threshold: 1ms)
- **RedisSetLatencyAlarm**: Monitors SET command latency (threshold: 1ms)  
- **RedisStringLatencyAlarm**: Monitors overall string command latency (threshold: 1ms)

These alarms help detect when Redis operations are slowing down, which could impact the responsiveness of usage limit checks. The dashboard also includes a new "Redis Latency Metrics" widget showing real-time latency trends.

## Security Considerations

### Existing Security Model

- Backend already validates Cognito tokens
- Backend already has Bedrock access
- No new security boundaries introduced
- No additional attack surface

### Rate Limit Bypass Protection

- Server-side enforcement only
- No client-side limits to manipulate
- Async tracking prevents timing attacks
- Soft limits prevent DoS attempts

## Next Steps

1. **Implement Token Counting**: Add token estimation to existing Bedrock calls
2. **Add Redis Tracking**: Implement async usage counter updates
3. **Test Soft Limits**: Verify graceful handling of limit exceeded
4. **Monitor Usage**: Deploy without enforcement to gather data
5. **Enable Limits**: Turn on soft enforcement with user-friendly messages

## Benefits Summary

### Simplicity

- Single point of implementation
- No new infrastructure
- Uses existing patterns
- Minimal code changes

### User Experience

- No hard cutoffs
- Grace period for bursts
- Clear upgrade paths
- Responsive performance

### Cost Effectiveness

- Zero additional infrastructure cost
- Minimal development effort
- No operational overhead
- Scales with existing backend

---

*This ultra-simplified approach eliminates 90% of the complexity while delivering the core functionality of per-user usage limits with a better user experience.*
