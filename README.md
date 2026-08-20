# LocalStack SQS → Lambda → S3 实践项目

本地 AWS Serverless 练习：通过 Docker Compose 启动 LocalStack，用 SQS 消息触发 Lambda，将订单状态改为 `approved` 后写入 S3。

## 架构与流程

```
SQS (order-queue)
  → Lambda (process-order)
  → S3 (order-bucket/orders/{order_id}.json)
```

1. 客户端向 `order-queue` 发送 JSON 消息，例如 `{"order_id":"12345","status":"pending"}`
2. SQS Event Source Mapping 自动触发 `process-order` Lambda
3. Lambda 读取消息，将 `status` 修改为 `approved`
4. Lambda 将完整订单对象写入 `s3://order-bucket/orders/{order_id}.json`

所有 AWS 资源均通过 **AWS CLI + LocalStack** 创建，未使用 Terraform / CDK。

## 前置依赖

- [Docker](https://docs.docker.com/get-docker/)
- [Docker Compose](https://docs.docker.com/compose/install/)（Docker Desktop 通常已包含）
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

验证安装：

```bash
docker --version
docker compose version
aws --version
```

## 项目文件

| 文件 | 说明 |
| --- | --- |
| `docker-compose.yml` | 启动 LocalStack |
| `setup.sh` | 创建 SQS、S3、Lambda 及 Event Source Mapping |
| `lambda.py` | Lambda 处理逻辑 |
| `send-message.sh` | 发送测试消息并验证 S3 结果 |

## 启动 LocalStack

```bash
docker compose up -d
```

确认 LocalStack 已就绪：

```bash
curl http://localhost:4566/_localstack/health
```

返回 JSON 且各服务状态为 `running` / `available` 即可继续。

## 初始化资源

```bash
chmod +x setup.sh send-message.sh
./setup.sh
```

`setup.sh` 会依次：

1. 等待 LocalStack health 就绪
2. 创建 `order-queue`（SQS）
3. 创建 `order-bucket`（S3）
4. 打包并部署 `process-order` Lambda
5. 创建 SQS → Lambda Event Source Mapping

脚本具备幂等性，重复执行不会重复创建已有资源。

## 端到端测试

```bash
./send-message.sh
```

脚本会：

1. 生成 `order_id`（默认 `order-<timestamp>`，可通过环境变量 `ORDER_ID` 指定）
2. 向 `order-queue` 发送 `{"order_id":"...","status":"pending"}`
3. 轮询等待 S3 对象出现
4. 打印对象内容并校验 `status == "approved"`

指定固定订单号示例：

```bash
ORDER_ID=12345 ./send-message.sh
```

## 手动验证命令

以下命令均指向 LocalStack（`http://localhost:4566`）。

### SQS

```bash
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1

aws --endpoint-url=http://localhost:4566 sqs get-queue-url --queue-name order-queue

aws --endpoint-url=http://localhost:4566 sqs send-message \
  --queue-url "$(aws --endpoint-url=http://localhost:4566 sqs get-queue-url --queue-name order-queue --query QueueUrl --output text)" \
  --message-body '{"order_id":"manual-001","status":"pending"}'
```

### S3

```bash
aws --endpoint-url=http://localhost:4566 s3 ls s3://order-bucket/orders/

aws --endpoint-url=http://localhost:4566 s3 cp s3://order-bucket/orders/manual-001.json -
```

### Lambda

```bash
aws --endpoint-url=http://localhost:4566 lambda get-function --function-name process-order

aws --endpoint-url=http://localhost:4566 lambda invoke \
  --function-name process-order \
  --payload '{"Records":[{"body":"{\"order_id\":\"invoke-001\",\"status\":\"pending\"}"}]}' \
  /tmp/lambda-output.json

cat /tmp/lambda-output.json
```

### Event Source Mapping

```bash
aws --endpoint-url=http://localhost:4566 lambda list-event-source-mappings \
  --function-name process-order
```

确认返回结果中 `State` 为 `Enabled`，且 `EventSourceArn` 指向 `order-queue`。

## 常见问题

### LocalStack health 尚未 ready

现象：`setup.sh` 或 `curl` 连接失败。

处理：

```bash
docker compose up -d
curl http://localhost:4566/_localstack/health
```

等待 health 返回正常后再执行 `./setup.sh`。

### docker.sock 未挂载导致 Lambda runtime 无法运行

Lambda 在 LocalStack 中通过 Docker 启动运行时容器，必须在 `docker-compose.yml` 中挂载：

```yaml
volumes:
  - /var/run/docker.sock:/var/run/docker.sock
```

若 Lambda 创建后长时间处于 `Pending`，或 invoke 失败，请检查 Docker 是否运行、挂载是否正确。

### Lambda 中不能把 `localhost:4566` 当作 LocalStack 地址

Lambda 运行在独立容器中，`localhost` 指向 Lambda 自身，而不是 LocalStack 主容器。

错误示例：

```python
boto3.client("s3", endpoint_url="http://localhost:4566")
```

### 应使用 `AWS_ENDPOINT_URL`

LocalStack 会在 Lambda 运行时注入 `AWS_ENDPOINT_URL`。本项目在 `lambda.py` 中显式使用：

```python
boto3.client("s3", endpoint_url=os.environ.get("AWS_ENDPOINT_URL"))
```

这样在 LocalStack 内可正确访问 S3；部署到真实 AWS 时，不设置该变量则会走默认 AWS 端点。

## 停止与清理

```bash
docker compose down
```

LocalStack 数据默认保存在 `./volume/`（已在 `.gitignore` 中忽略）。
