#!/bin/bash

set -e

STACK_NAME="cloudfront-distribution-prod"
TEMPLATE_FILE="cloudformation/cloudfront-distribution-import.yaml"
DISTRIBUTION_ID="E2OQJHK7C3ODXF"
REGION="us-east-1"  # CloudFront is global but managed in us-east-1

echo "🚀 Importing CloudFront Distribution $DISTRIBUTION_ID into CloudFormation..."

# Create the import resources file
cat > /tmp/cloudfront-import-resources.json << EOF
[
  {
    "ResourceType": "AWS::CloudFront::Distribution",
    "LogicalResourceId": "AppCloudFrontDistribution",
    "ResourceIdentifier": {
      "Id": "$DISTRIBUTION_ID"
    }
  }
]
EOF

echo "📄 Created import resources mapping file"

# Validate the template first
echo "✅ Validating CloudFormation template..."
aws cloudformation validate-template \
  --template-body file://$TEMPLATE_FILE \
  --region $REGION

# Create the change set for import
echo "📝 Creating import change set..."
aws cloudformation create-change-set \
  --stack-name $STACK_NAME \
  --change-set-name import-cloudfront-distribution \
  --change-set-type IMPORT \
  --resources-to-import file:///tmp/cloudfront-import-resources.json \
  --template-body file://$TEMPLATE_FILE \
  --parameters ParameterKey=Environment,ParameterValue=prod \
  --region $REGION \
  --capabilities CAPABILITY_IAM

echo "⏳ Waiting for change set to be created..."
aws cloudformation wait change-set-create-complete \
  --stack-name $STACK_NAME \
  --change-set-name import-cloudfront-distribution \
  --region $REGION

echo "📋 Describing change set..."
aws cloudformation describe-change-set \
  --stack-name $STACK_NAME \
  --change-set-name import-cloudfront-distribution \
  --region $REGION

echo ""
echo "🎯 Ready to execute import!"
echo "To proceed with the import, run:"
echo ""
echo "aws cloudformation execute-change-set \\"
echo "  --stack-name $STACK_NAME \\"
echo "  --change-set-name import-cloudfront-distribution \\"
echo "  --region $REGION"
echo ""
echo "Then monitor with:"
echo "aws cloudformation wait stack-import-complete --stack-name $STACK_NAME --region $REGION"

# Clean up temp file
rm -f /tmp/cloudfront-import-resources.json

echo "✨ Import preparation complete!"