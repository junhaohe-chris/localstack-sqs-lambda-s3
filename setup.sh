#!/usr/bin/env bash
set -euo pipefail

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

ENDPOINT_URL="http://localhost:4566"

aws_local() {
  aws --endpoint-url="${ENDPOINT_URL}" "$@"
}

aws_local sqs create-queue \
  --queue-name order-queue 

aws_local s3api create-bucket \
--bucket order-bucket

zip -q lambda.zip lambda.py

aws_local lambda create-function \
  --function-name process-order \
  --runtime python3.12 \
  --handler lambda.lambda_handler \
  --role arn:aws:iam::000000000000:role/lambda-role \
  --timeout 30 \
  --zip-file "fileb://$(pwd)/lambda.zip"

QUEUE_ARN="$(
  aws_local sqs get-queue-attributes \
  --queue-url "$(aws_local sqs get-queue-url \
    --queue-name order-queue \
    --query QueueUrl \
    --output text)" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' \
  --output text
  )"

aws_local lambda create-event-source-mapping \
  --function-name process-order \
  --event-source-arn "${QUEUE_ARN}" \
  --batch-size 1 \
  --enabled


