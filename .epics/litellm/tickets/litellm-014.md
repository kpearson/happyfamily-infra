# Migrate to 100% LiteLLM Traffic (Phase 4)

## Description
Enable feature flag for all users, routing 100% of production traffic through LiteLLM

## Dependencies
- litellm-013

## Acceptance Criteria
- [ ] Feature flag enabled for 100% of users (USE_LITELLM=true for all)
- [ ] Bedrock Gateway receiving 0 requests (verified in logs over 10-minute window)
- [ ] LiteLLM receiving all production traffic (request count matches baseline)
- [ ] Error rate below 1% across all traffic
- [ ] Latency p95 below 3 seconds across all traffic
- [ ] No CloudWatch alarms in ALARM state
- [ ] All active users successfully making requests (verified in database)
- [ ] Token tracking accurate with no null/zero token counts
- [ ] No user-reported issues for first 4 hours of 100% traffic

## Technical Notes
- This is the critical migration moment - have rollback procedure ready
- Monitor intensively for first 2-4 hours
- Keep Bedrock Gateway running (desired count 1) for quick rollback
- If any issues, immediately rollback to 50% or 0% via feature flag
