import json
import os

import boto3

s3 = boto3.client("s3", endpoint_url=os.environ.get("AWS_ENDPOINT_URL"))


def lambda_handler(event, context):
    for record in event["Records"]:
        order = json.loads(record["body"])
        order_id = order["order_id"]
        order["status"] = "approved"
        s3.put_object(
            Bucket="order-bucket",
            Key=f"orders/{order_id}.json",
            Body=json.dumps(order),
            ContentType="application/json",
        )
    return {"statusCode": 200}
