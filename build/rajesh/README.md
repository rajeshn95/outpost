### Run the following commands

```
docker-compose -f compose.yml -f compose-rabbitmq.yml -f compose-postgres.yml up
```

---

```
curl --location --request PUT "localhost:3333/api/v1/betatest" \
--header "Authorization: Bearer apikey"
```

---

```
curl --location "localhost:3333/api/v1/betatest/destinations" \
--header "Content-Type: application/json" \
--header "Authorization: Bearer apikey" \
--data '{
    "type": "webhook",
    "topics": ["*"],
    "config": {
        "url": "'"https://webhook.site/f66a43ec-c0dc-45d3-a7a1-a229b25a8f66"'"
     }
 }'
```

---

```
curl --location "localhost:3333/api/v1/publish" \
--header "Content-Type: application/json" \
--header "Authorization: Bearer apikey" \
--data '{
    "tenant_id": "'"betatest"'",
    "topic": "user.created",
    "eligible_for_retry": true,
    "metadata": {
        "meta": "data"
    },
    "data": {
        "user_id": "userid"
    }
}'
```

---

```
curl "localhost:3333/api/v1/betatest/portal" \
--header "Authorization: Bearer apikey"
```

---

## How to run locally with local image

### Phase 1: Start environment

1: Copy `.env.example` to `.env` to use the default environment variables.

```sh
$ cp .env.example .env
```

2: Create `outpost` Docker network shared by all of your containers

```sh
$ make network
# docker network create outpost
```

3: Choose internal MQs

Outpost relies on a few mqs (deliverymq, logmq, etc.) to function. There's a [Docker Compose file](../../build/dev/compose.yml) that will start a few different supported queues:

You must choose one to run with your services and set it up in your `.env`.

- To configure RabbitMQ

```
DELIVERY_RABBITMQ_SERVER_URL="amqp://guest:guest@rabbitmq:5672"
DELIVERY_RABBITMQ_EXCHANGE="outpost_delivery"
DELIVERY_RABBITMQ_QUEUE="outpost.delivery"

LOG_RABBITMQ_SERVER_URL="amqp://guest:guest@rabbitmq:5672"
LOG_RABBITMQ_EXCHANGE="outpost_log"
LOG_RABBITMQ_QUEUE="outpost.log"
```

4: Start services

```sh
# create a shared Docker network for all Outpost Docker Compose stacks
$ make network

$ make up

# ... to stop
$ make down
```

The command `make up` will start 2 Docker Compose stacks: [outpost](../../build/dev/compose.yml) and [dep](../../build/dev/dep/compose.yml).

Once started, please check the log to see when your service is up. As the Docker containers are tuned for development flow (with live reload), it will take a minute or so the first time as it proceeds to download dependencies. When the API server has started, you can run a healthcheck to confirm that the service is up:

```sh
$ curl localhost:3333/api/v1/healthz
OK%
```
