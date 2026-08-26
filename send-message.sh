#!/usr/bin/env bash

export AWS_ACCESS_KEY_ID=test 
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

ENDPOINT_URL="http://localhost:4566"

aws_local() {
  aws --endpoint-url="${ENDPOINT_URL}" "$@"
}

id="${ORDER_ID:-order-$(date +%Y%m%d-%H%M%S)}"

aws_local sqs send-message \
  --queue-url "$(aws_local sqs get-queue-url \
    --queue-name order-queue \
    --query QueueUrl \
    --output text)" \
  --message-body "{\"order_id\":\"$id\",\"status\":\"pending\"}" >/dev/null