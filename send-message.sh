#!/usr/bin/env bash
set -euo pipefail

export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

ENDPOINT_URL="http://localhost:4566"
MAX_ATTEMPTS=30
RETRY_INTERVAL=2

aws_local() {
  aws --endpoint-url="${ENDPOINT_URL}" "$@"
}

ORDER_ID="${ORDER_ID:-order-$(date +%s)}"
S3_KEY="orders/${ORDER_ID}.json"
MESSAGE_BODY="$(printf '{"order_id":"%s","status":"pending"}' "${ORDER_ID}")"

QUEUE_URL="$(aws_local sqs get-queue-url --queue-name order-queue --query 'QueueUrl' --output text)"

echo "Sending message to order-queue ..."
echo "  order_id: ${ORDER_ID}"
echo "  body:     ${MESSAGE_BODY}"

aws_local sqs send-message \
  --queue-url "${QUEUE_URL}" \
  --message-body "${MESSAGE_BODY}"

echo "Waiting for s3://order-bucket/${S3_KEY} ..."

attempt=1
while [ "${attempt}" -le "${MAX_ATTEMPTS}" ]; do
  if aws_local s3api head-object --bucket order-bucket --key "${S3_KEY}" >/dev/null 2>&1; then
    echo "Object found after ${attempt} attempt(s)."
    break
  fi

  if [ "${attempt}" -eq "${MAX_ATTEMPTS}" ]; then
    echo "Timed out waiting for s3://order-bucket/${S3_KEY}" >&2
    exit 1
  fi

  sleep "${RETRY_INTERVAL}"
  attempt=$((attempt + 1))
done

echo "S3 object content:"
OBJECT_CONTENT="$(aws_local s3 cp "s3://order-bucket/${S3_KEY}" -)"
echo "${OBJECT_CONTENT}"

STATUS="$(printf '%s' "${OBJECT_CONTENT}" | python3 -c 'import json, sys; print(json.load(sys.stdin)["status"])')"

if [ "${STATUS}" != "approved" ]; then
  echo "Expected status \"approved\", got \"${STATUS}\"" >&2
  exit 1
fi

echo "Validation passed: status is approved."
