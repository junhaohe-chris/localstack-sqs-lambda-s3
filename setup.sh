#!/usr/bin/env bash
set -euo pipefail

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

ENDPOINT_URL="http://localhost:4566"
HEALTH_URL="${ENDPOINT_URL}/_localstack/health"

aws_local() {
  aws --endpoint-url="${ENDPOINT_URL}" "$@"
}

echo "Waiting for LocalStack at ${HEALTH_URL} ..."
until curl -sf "${HEALTH_URL}" >/dev/null; do
  sleep 2
done
echo "LocalStack is ready."

if aws_local sqs get-queue-url --queue-name order-queue >/dev/null 2>&1; then
  echo "SQS queue order-queue already exists, skipping."
else
  aws_local sqs create-queue --queue-name order-queue
  echo "Created SQS queue order-queue."
fi

if aws_local s3api head-bucket --bucket order-bucket >/dev/null 2>&1; then
  echo "S3 bucket order-bucket already exists, skipping."
else
  aws_local s3api create-bucket --bucket order-bucket
  echo "Created S3 bucket order-bucket."
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
(
  cd "${SCRIPT_DIR}"
  zip -q lambda.zip lambda.py
)
echo "Packaged lambda.zip from lambda.py."

if aws_local lambda get-function --function-name process-order >/dev/null 2>&1; then
  echo "Lambda function process-order already exists, skipping."
else
  aws_local lambda create-function \
    --function-name process-order \
    --runtime python3.12 \
    --handler lambda.lambda_handler \
    --role arn:aws:iam::000000000000:role/lambda-role \
    --timeout 30 \
    --zip-file "fileb://${SCRIPT_DIR}/lambda.zip"
  echo "Created Lambda function process-order."
fi

echo "Waiting for process-order to become Active ..."
aws_local lambda wait function-active-v2 --function-name process-order
echo "Lambda function process-order is Active."

QUEUE_URL="$(aws_local sqs get-queue-url --queue-name order-queue --query 'QueueUrl' --output text)"
QUEUE_ARN="$(aws_local sqs get-queue-attributes \
  --queue-url "${QUEUE_URL}" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' \
  --output text)"
echo "order-queue ARN: ${QUEUE_ARN}"

EXISTING_MAPPING_UUID="$(aws_local lambda list-event-source-mappings \
  --function-name process-order \
  --query "EventSourceMappings[?EventSourceArn=='${QUEUE_ARN}'].UUID | [0]" \
  --output text)"

if [ "${EXISTING_MAPPING_UUID}" != "None" ] && [ -n "${EXISTING_MAPPING_UUID}" ]; then
  echo "Event source mapping for order-queue already exists (${EXISTING_MAPPING_UUID}), skipping."
else
  aws_local lambda create-event-source-mapping \
    --function-name process-order \
    --event-source-arn "${QUEUE_ARN}" \
    --batch-size 1 \
    --enabled
  echo "Created event source mapping from order-queue to process-order."
fi

