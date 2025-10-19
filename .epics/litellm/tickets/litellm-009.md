# Verify Monitoring Stack Integration (Phase 2 Acceptance)

## Description
Validate Prometheus metrics collection and Grafana dashboards are operational with LiteLLM data.

Key functions:
- verify_prometheus_targets(prometheus_url: str) -> TargetStatus: Check scrape target status using GET /api/v1/targets endpoint
- verify_grafana_datasource(grafana_url: str, admin_password: str) -> DataSourceStatus: Test Prometheus datasource connection via Grafana API
- verify_token_tracking(db_conn: str, min_requests: int = 1) -> TokenTrackingStatus: Query litellm_spend table for token counts and cost attribution

## Dependencies
- litellm-007
- litellm-008

## Acceptance Criteria
- [ ] Prometheus scraping LiteLLM metrics (target status=up in /api/v1/targets)
- [ ] LiteLLM /metrics endpoint returning prometheus format metrics
- [ ] Grafana accessible at https://steadyvoice.ai/grafana
- [ ] Grafana login successful with admin password from SSM
- [ ] Prometheus datasource configured and test successful (Data source is working)
- [ ] LiteLLM dashboard imported and showing data in at least one panel
- [ ] Test API requests appear in Grafana dashboard metrics
- [ ] Token tracking working (all token fields > 0 in litellm_spend table)
- [ ] All acceptance criteria from section 10.2 (Phase 2) pass

## Technical Notes
- This is the Phase 2 gate - ensures monitoring operational before production traffic
- Prometheus scrapes every 10 seconds from litellm.prod.happyfamily.local:4000/metrics
- Grafana datasource URL: http://prometheus.prod.happyfamily.local:9090
- May take 1-2 minutes for first metrics to appear in dashboards
- Verify at least 1 test request logged with token counts in database
