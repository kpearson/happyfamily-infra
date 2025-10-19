# Performance Optimization and Load Testing

## Description
Conduct load testing at production scale and optimize LiteLLM configuration for performance.

Key functions:
- run_sustained_load_test(target_url: str, rps: int, duration_minutes: int) -> LoadTestResults: Execute sustained load test using locust or k6 with specified requests per second
- run_burst_test(target_url: str, concurrent_users: int, duration_minutes: int) -> BurstTestResults: Test burst capacity with high concurrent request load
- analyze_performance_metrics(cloudwatch_namespace: str, metric_names: List[str], test_period: TimeRange) -> PerformanceReport: Query CloudWatch for CPU, memory, latency, and error rate during load test
- test_database_failure(sg_id: str, restore_delay_seconds: int = 60) -> FailureRecoveryMetrics: Simulate database failure by revoking RDS security group ingress temporarily

## Dependencies
- litellm-009

## Acceptance Criteria
- [ ] Load test completed with 10 requests/second for 10 minutes (sustained load test)
- [ ] Burst test completed with 50 requests/second for 1 minute
- [ ] Concurrent users test completed with 20 concurrent chat sessions
- [ ] p95 response time < 2 seconds under sustained load
- [ ] Error rate < 1% under sustained load
- [ ] CPU utilization < 70% under sustained load
- [ ] No database connection pool exhaustion during load tests
- [ ] Auto-scaling behavior validated (initial state 1 task, scales to 2 at 80% CPU, scales to 3 at 85% CPU, scales in to 1 after cooldown)
- [ ] Auto-scaling scale-out timing verified (task count increases within 2 minutes of threshold breach)
- [ ] Auto-scaling scale-in protection verified (never scales below min=1)
- [ ] Database failure tested (revoke RDS security group ingress, verify 503 errors with database unavailable message)
- [ ] Database recovery tested (restore security group ingress, verify LiteLLM resumes normal operation within 30 seconds)
- [ ] Connection pool exhaustion tested (high concurrent load exceeding pool size, verify requests queue or fail gracefully without crash)

## Technical Notes
- Use locust or k6 for load testing
- Test scenarios in section 9.3 of spec
- Monitor CloudWatch metrics during tests
- Optimize database connection pool if needed
- Tune auto-scaling thresholds based on results
- Database failure simulation: Temporarily revoke RDS security group rule allowing LiteLLM access
- Expected behavior during DB failure: LiteLLM returns 503 with error message, does not crash
- Auto-scaling test: Use sustained CPU load to trigger scale-out, then reduce load to trigger scale-in
