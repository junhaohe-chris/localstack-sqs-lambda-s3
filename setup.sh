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
