#!/bin/bash
# Emergency Bedrock Cost Analysis Script

echo "=== BEDROCK EMERGENCY COST AUDIT ==="
echo "Current time: $(date)"
echo ""

# Check all regions for Bedrock activity
echo "1. Checking for Bedrock resources across all regions..."
for region in us-east-1 us-west-2 eu-west-1 ap-southeast-1; do
    echo "Region: $region"
    
    # Check provisioned throughput
    echo "  - Provisioned throughput:"
    aws bedrock list-provisioned-model-throughputs --region $region 2>/dev/null | jq '.provisionedModelSummaries | length' || echo "    Error checking"
    
    # Check invocation jobs
    echo "  - Active invocation jobs:"
    aws bedrock list-model-invocation-jobs --region $region 2>/dev/null | jq '.invocationJobSummaries | length' || echo "    Error checking"
    
    echo ""
done

# Get today's cost breakdown
echo "2. Today's Bedrock costs by hour (last 12 hours):"
START_DATE=$(date -u -v-1d +%Y-%m-%d)
END_DATE=$(date -u +%Y-%m-%d)

aws ce get-cost-and-usage \
    --time-period Start=$START_DATE,End=$END_DATE \
    --granularity HOURLY \
    --metrics "UnblendedCost" \
    --filter '{"Dimensions": {"Key": "SERVICE", "Values": ["Claude Sonnet 4 (Amazon Bedrock Edition)"]}}' \
    --output json 2>/dev/null | jq -r '.ResultsByTime[] | "\(.TimePeriod.Start): $\(.Total.UnblendedCost.Amount)"' || echo "Error getting costs"

echo ""
echo "3. Checking for model invocation logging configuration..."
aws bedrock get-model-invocation-logging-configuration --region us-east-1 2>/dev/null | jq '.' || echo "No logging configured"

echo ""
echo "4. Recent CloudTrail events for Bedrock (last 10):"
aws cloudtrail lookup-events \
    --lookup-attributes AttributeKey=EventName,AttributeValue=InvokeModel \
    --max-items 10 \
    --region us-east-1 2>/dev/null | jq '.Events[] | {time: .EventTime, user: .Username, source: .SourceIPAddress}' || echo "No CloudTrail access"

echo ""
echo "=== IMMEDIATE ACTIONS NEEDED ==="
echo "1. Check your application logs for Bedrock API calls"
echo "2. Look for any loops or automated processes calling Bedrock"
echo "3. Check API Gateway or Lambda functions that might be invoking Bedrock"
echo "4. Consider implementing AWS Service Control Policies to block Bedrock temporarily"