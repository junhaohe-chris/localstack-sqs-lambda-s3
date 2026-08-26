# LocalStack SQS -> Lambda -> S3 Demo

## 项目简介

本项目使用LocalStack在本地模拟 AWS 服务，实现一个简单的事件驱动流程：

## 项目文件

`setup.sh`

用于初始化LocalStack中需要的AWS资源

主要步骤

1. 创建SQS Queue: `order-queue`
2. 创建S3 Bucket: `order-bucket`
3. 打包`lambda.py`为`lambda.zip`
4. 创建Lambda Function: `process-order`
5. 创建SQS->Lambda Event Source Mapping

`send-message.sh`

用于向`order-queue`发送测试订单消息

`lambda.py`

1. 将order存储到order-bucket中

## 常用命令

```shell
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
```

检查SQS Queue
```shell
aws --endpoint-url=http://localhost:4566 \
  sqs list-queues
```

检查Lambda
```shell
aws --endpoint-url=http://localhost:4566 \
  lambda list-functions
```

检查Mapping
```shell
aws --endpoint-url=http://localhost:4566 \
  lambda list-event-source-mappings \
  --function-name process-order
```

检查S3 Bucket
```shell
aws --endpoint-url=http://localhost:4566 \
  s3 ls s3://order-bucket/orders/
```