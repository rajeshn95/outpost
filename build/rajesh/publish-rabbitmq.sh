#!/bin/bash

# Usage: ./publish-rabbitmq.sh 10

if [ -z "$1" ]; then
  echo "Usage: $0 <number_of_requests>"
  exit 1
fi

COUNT=$1
TOPICS=("user.created" "user.updated" "user.deleted")
TENANTS=("betatest" "apple")

# RabbitMQ Configuration
PUBLISH_RABBITMQ_SERVER_URL="amqp://guest:guest@localhost:5673"
PUBLISH_RABBITMQ_EXCHANGE="outpost"
PUBLISH_RABBITMQ_QUEUE="publish"

# Function to send requests to RabbitMQ using amqp-publish (if available)
send_to_rabbitmq_amqp_tools() {
  local tenant=$1
  local count=$2
  
  for ((i=1; i<=count; i++)); do
    TOPIC=${TOPICS[$RANDOM % ${#TOPICS[@]}]}
    USER_ID="userid_${tenant}_$i"
    META_DATA="meta_${tenant}_$i"

    # Create JSON message
    JSON_MESSAGE=$(cat <<EOF
{
  "tenant_id": "$tenant",
  "topic": "$TOPIC",
  "eligible_for_retry": true,
  "metadata": {
    "meta": "$META_DATA"
  },
  "data": {
    "user_id": "$USER_ID"
  }
}
EOF
)

    # Send to RabbitMQ using amqp-publish
    echo "$JSON_MESSAGE" | amqp-publish \
      --url="$PUBLISH_RABBITMQ_SERVER_URL" \
      --exchange="$PUBLISH_RABBITMQ_EXCHANGE" \
      --routing-key="$PUBLISH_RABBITMQ_QUEUE"

    echo " -> Sent RabbitMQ message $i for tenant $tenant with topic: $TOPIC"
  done
}

# Function to send requests to RabbitMQ using curl (if RabbitMQ Management API is enabled)
send_to_rabbitmq_curl() {
  local tenant=$1
  local count=$2
  
  for ((i=1; i<=count; i++)); do
    TOPIC=${TOPICS[$RANDOM % ${#TOPICS[@]}]}
    USER_ID="userid_${tenant}_$i"
    META_DATA="meta_${tenant}_$i"

    # Create JSON message
    JSON_MESSAGE=$(cat <<EOF
{
  "tenant_id": "$tenant",
  "topic": "$TOPIC",
  "eligible_for_retry": true,
  "metadata": {
    "meta": "$META_DATA"
  },
  "data": {
    "user_id": "$USER_ID"
  }
}
EOF
)

    # Send to RabbitMQ using Management API (requires management plugin)
    curl --silent --location "http://localhost:15672/api/exchanges/%2F/outpost/publish" \
      --header "Content-Type: application/json" \
      --header "Authorization: Basic $(echo -n 'guest:guest' | base64)" \
      --data "{
        \"properties\": {
          \"delivery_mode\": 2,
          \"content_type\": \"application/json\"
        },
        \"routing_key\": \"$PUBLISH_RABBITMQ_QUEUE\",
        \"payload\": $(echo "$JSON_MESSAGE" | jq -c .),
        \"payload_encoding\": \"string\"
      }"

    echo " -> Sent RabbitMQ message $i for tenant $tenant with topic: $TOPIC"
  done
}

# Function to send requests to RabbitMQ using Python (if available)
send_to_rabbitmq_python() {
  local tenant=$1
  local count=$2
  
  # Create Python script for RabbitMQ publishing
  cat > /tmp/rabbitmq_publisher.py << 'EOF'
import pika
import json
import sys

def publish_message(tenant, topic, user_id, meta_data, server_url, exchange, queue):
    try:
        # Parse connection URL
        credentials = pika.PlainCredentials('guest', 'guest')
        parameters = pika.ConnectionParameters('localhost', 5673, '/', credentials)
        connection = pika.BlockingConnection(parameters)
        channel = connection.channel()
        
        # Declare exchange and queue
        channel.exchange_declare(exchange=exchange, exchange_type='direct', durable=True)
        channel.queue_declare(queue=queue, durable=True)
        channel.queue_bind(exchange=exchange, queue=queue, routing_key=queue)
        
        # Create message
        message = {
            "tenant_id": tenant,
            "topic": topic,
            "eligible_for_retry": True,
            "metadata": {
                "meta": meta_data
            },
            "data": {
                "user_id": user_id
            }
        }
        
        # Publish message
        channel.basic_publish(
            exchange=exchange,
            routing_key=queue,
            body=json.dumps(message),
            properties=pika.BasicProperties(
                delivery_mode=2,  # make message persistent
                content_type='application/json'
            )
        )
        
        print(f" -> Sent RabbitMQ message for tenant {tenant} with topic: {topic}")
        connection.close()
        return True
    except Exception as e:
        print(f"Error publishing to RabbitMQ: {e}")
        return False

if __name__ == "__main__":
    if len(sys.argv) != 7:
        print("Usage: python3 rabbitmq_publisher.py <tenant> <topic> <user_id> <meta_data> <server_url> <exchange>")
        sys.exit(1)
    
    tenant, topic, user_id, meta_data, server_url, exchange = sys.argv[1:7]
    publish_message(tenant, topic, user_id, meta_data, server_url, exchange, "publish")
EOF

  for ((i=1; i<=count; i++)); do
    TOPIC=${TOPICS[$RANDOM % ${#TOPICS[@]}]}
    USER_ID="userid_${tenant}_$i"
    META_DATA="meta_${tenant}_$i"

    python3 /tmp/rabbitmq_publisher.py "$tenant" "$TOPIC" "$USER_ID" "$META_DATA" "$PUBLISH_RABBITMQ_SERVER_URL" "$PUBLISH_RABBITMQ_EXCHANGE"
  done
  
  # Clean up
  rm -f /tmp/rabbitmq_publisher.py
}

# Function to send requests to Outpost API (original method)
send_to_outpost_api() {
  local tenant=$1
  local count=$2
  
  for ((i=1; i<=count; i++)); do
    TOPIC=${TOPICS[$RANDOM % ${#TOPICS[@]}]}
    USER_ID="userid_${tenant}_$i"
    META_DATA="meta_${tenant}_$i"

    curl --silent --location "http://localhost:3333/api/v1/publish" \
      --header "Content-Type: application/json" \
      --header "Authorization: Bearer apikey" \
      --data "{
        \"tenant_id\": \"$tenant\",
        \"topic\": \"$TOPIC\",
        \"eligible_for_retry\": true,
        \"metadata\": {
            \"meta\": \"$META_DATA\"
        },
        \"data\": {
            \"user_id\": \"$USER_ID\"
        }
      }"

    echo " -> Sent Outpost API request $i for tenant $tenant with topic: $TOPIC"
  done
}

echo "RabbitMQ Configuration:"
echo "  Server URL: $PUBLISH_RABBITMQ_SERVER_URL"
echo "  Exchange: $PUBLISH_RABBITMQ_EXCHANGE"
echo "  Queue: $PUBLISH_RABBITMQ_QUEUE"
echo ""

# Check which method is available
if command -v amqp-publish &> /dev/null; then
    echo "Using amqp-tools method..."
    METHOD="amqp_tools"
elif command -v python3 &> /dev/null && python3 -c "import pika" 2>/dev/null; then
    echo "Using Python pika method..."
    METHOD="python"
elif command -v curl &> /dev/null; then
    echo "Using Outpost API method (fallback)..."
    METHOD="outpost_api"
else
    echo "No suitable method found. Please install amqp-tools or Python pika."
    exit 1
fi

echo "Starting parallel requests for ${#TENANTS[@]} tenants..."
echo "Tenants: ${TENANTS[*]}"
echo "Requests per tenant: $COUNT"
echo "Total requests: $((COUNT * ${#TENANTS[@]}))"
echo "----------------------------------------"

# Start background processes for each tenant
for tenant in "${TENANTS[@]}"; do
  case $METHOD in
    "amqp_tools")
      send_to_rabbitmq_amqp_tools "$tenant" "$COUNT" &
      ;;
    "python")
      send_to_rabbitmq_python "$tenant" "$COUNT" &
      ;;
    "outpost_api")
      send_to_outpost_api "$tenant" "$COUNT" &
      ;;
  esac
  echo "Started background process for tenant: $tenant"
done

# Wait for all background processes to complete
wait

echo "----------------------------------------"
echo "All requests completed!" 