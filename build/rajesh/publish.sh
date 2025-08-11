#!/bin/bash

# Usage: ./publish.sh 10

if [ -z "$1" ]; then
  echo "Usage: $0 <number_of_requests>"
  exit 1
fi

COUNT=$1
TOPICS=("user.created" "user.updated" "user.deleted")
TENANTS=("betatest" "apple")

# Function to send requests for a specific tenant
send_requests_for_tenant() {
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

    echo " -> Sent request $i for tenant $tenant with topic: $TOPIC"
  done
}

echo "Starting parallel requests for ${#TENANTS[@]} tenants..."
echo "Tenants: ${TENANTS[*]}"
echo "Requests per tenant: $COUNT"
echo "Total requests: $((COUNT * ${#TENANTS[@]}))"
echo "----------------------------------------"

# Start background processes for each tenant
for tenant in "${TENANTS[@]}"; do
  send_requests_for_tenant "$tenant" "$COUNT" &
  echo "Started background process for tenant: $tenant"
done

# Wait for all background processes to complete
wait

echo "----------------------------------------"
echo "All requests completed!"
