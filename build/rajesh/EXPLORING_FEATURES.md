# What Outpost is (in short)

Open-source, self-hostable outbound webhooks infrastructure. It lets your app publish events (API or MQ) and reliably deliver them to user-configured destinations with at-least-once guarantees, retries, a tenant user portal, and OTEL metrics. ([outpost.hookdeck.com][1])

# Core capabilities (quick map)

- **Destinations (today):** Webhook, Hookdeck Event Gateway, AWS SQS, AWS Kinesis, Azure Service Bus, RabbitMQ. **Planned:** GCP Pub/Sub, EventBridge, Kafka. ([outpost.hookdeck.com][1])
- **Multi-tenant model:** Tenants you define; all resources scoped per tenant. ([outpost.hookdeck.com][2])
- **Topics & fan-out:** Destinations subscribe to topics; one event can deliver to many destinations. ([outpost.hookdeck.com][3])
- **Publish paths:** HTTP `POST /publish` or via a publish queue (RabbitMQ/SQS/PubSub). ([outpost.hookdeck.com][4])
- **Delivery semantics:** At-least-once; automatic retries (exponential backoff), manual retry via API/portal; destination auto-disable after failure threshold. ([outpost.hookdeck.com][5])
- **Webhook best practices:** Adds ID, timestamp, topic, signature headers; customizable header prefix / signature algorithm & templates. ([outpost.hookdeck.com][5])
- **Tenant User Portal:** Let users add/edit/disable destinations, browse events & retries; JWT bootstrapped; theming & branding. ([outpost.hookdeck.com][6])
- **Observability:** OpenTelemetry histograms for delivery latency, counts, API metrics; bring your own collector. ([outpost.hookdeck.com][7])
- **Logging & audit:** `LOG_LEVEL`, optional `AUDIT_LOG`. ([outpost.hookdeck.com][8])
- **SDKs:** TS/JS, Go, Python generated from OpenAPI. ([outpost.hookdeck.com][9])

# Local setup (fast path)

1. **Spin up with Docker Compose** (RabbitMQ or LocalStack SQS):

```bash
git clone https://github.com/hookdeck/outpost.git
cd outpost/examples/docker-compose
cp .env.example .env   # set API_KEY, AES_ENCRYPTION_SECRET, POSTGRES_URL, REDIS_*
# Choose one
docker-compose -f compose.yml -f compose-rabbitmq.yml -f compose-postgres.yml up
# or
docker-compose -f compose.yml -f compose-awssqs.yml -f compose-postgres.yml up
```

Verify:

```bash
curl localhost:3333/api/v1/healthz   # expect: OK
```

([outpost.hookdeck.com][10])

# Minimal test harness (so you can see deliveries)

Use any endpoint you control. For quick local testing, you can point a destination to a Hookdeck capture URL, or expose your local server and log headers/body. ([outpost.hookdeck.com][10])

# End-to-end test plan (copy/paste)

> Replace `API_KEY`, `TENANT_ID`, and URLs.

## 0) Create a tenant

```bash
TENANT_ID=acme
API_KEY=your_api_key
curl -X PUT "http://localhost:3333/api/v1/$TENANT_ID" \
  -H "Authorization: Bearer $API_KEY"
```

([outpost.hookdeck.com][11])

## 1) Add a webhook destination

```bash
DEST_URL="https://example.test/webhooks"   # your capture endpoint
curl "http://localhost:3333/api/v1/$TENANT_ID/destinations" \
  -H "Authorization: Bearer $API_KEY" -H "Content-Type: application/json" \
  -d '{
    "type":"webhook",
    "topics":["*"],
    "config":{"url":"'"$DEST_URL"'"}
  }'
```

([outpost.hookdeck.com][12])

Grab the `id` from that response if you want to test “force to a specific destination.”

## 2) Publish an event (API path)

```bash
curl "http://localhost:3333/api/v1/publish" \
  -H "Authorization: Bearer $API_KEY" -H "Content-Type: application/json" \
  -d '{
    "tenant_id":"'"$TENANT_ID"'",
    "topic":"user.created",
    "eligible_for_retry": true,
    "metadata":{"trace_id":"t-123"},
    "data":{"user_id":"u_1"}
  }'
```

Verify your receiver saw a request with `X-...` headers. ([outpost.hookdeck.com][4])

## 3) Topic routing + fan-out

- Create **two** destinations with different `topics` (e.g., `["user.*"]` vs `["order.*"]`), publish to each topic, confirm only the matching one fires.
- Create **two** destinations both subscribing to `["user.created"]`, publish once, confirm **two** deliveries (fan-out). ([outpost.hookdeck.com][3])

## 4) Force delivery to a single destination

Publish with `destination_id` set; it delivers regardless of topic match:

```bash
curl "http://localhost:3333/api/v1/publish" \
  -H "Authorization: Bearer $API_KEY" -H "Content-Type: application/json" \
  -d '{"tenant_id":"'"$TENANT_ID"'","destination_id":"DEST_ID","data":{"forced":true}}'
```

([outpost.hookdeck.com][4])

## 5) Retry & backoff behavior

- Configure env: `MAX_RETRY_LIMIT` and `RETRY_INTERVAL_SECONDS`.
- Make your receiver return 500/timeout on first N attempts, then 200.
- Inspect attempts and retry via API:

```bash
# List tenant events
curl "http://localhost:3333/api/v1/$TENANT_ID/events" -H "Authorization: Bearer $API_KEY"

# For a given event_id, list delivery attempts
curl "http://localhost:3333/api/v1/$TENANT_ID/events/EVENT_ID/deliveries" \
  -H "Authorization: Bearer $API_KEY"

# Manual retry
curl -X POST "http://localhost:3333/api/v1/$TENANT_ID/destinations/DEST_ID/events/EVENT_ID/retry" \
  -H "Authorization: Bearer $API_KEY"
```

([outpost.hookdeck.com][5])

## 6) Auto-disable & Alerts

- Set `ALERT_CONSECUTIVE_FAILURE_COUNT` low (e.g., 3).
- Set `ALERT_AUTO_DISABLE_DESTINATION=true`.
- Set `ALERT_CALLBACK_URL` to your internal endpoint to receive alert JSON.
- Make the destination fail > N times; confirm:

  - You receive `alert.consecutive_failure` payload.
  - Destination becomes disabled at threshold (100%). ([outpost.hookdeck.com][13])

## 7) Webhook signature & headers

- By default you’ll see headers like `X-Event-ID`, `X-Event-Timestamp`, `X-Event-Topic`, and a signature header.
- You can tweak prefix and templates via env (`DESTINATIONS_WEBHOOK_*`).
- Write a quick verifier matching your chosen algorithm/encoding (default HMAC-SHA256, hex), and validate the signature against your configured secret(s). ([outpost.hookdeck.com][5])

## 8) Tenant User Portal

Generate a redirect URL (JWT is embedded), then open it:

```bash
curl "http://localhost:3333/api/v1/$TENANT_ID/portal" \
  -H "Authorization: Bearer $API_KEY"
# -> {"redirect_url":"http://localhost:3333?token=..."}
```

Use the portal to create/disable destinations and trigger manual retries; add `?theme=dark`. Configure `PORTAL_REFERER_URL`, branding, logos, and accent color as needed. ([outpost.hookdeck.com][10])

## 9) OpenTelemetry metrics

Enable with `OTEL_SERVICE_NAME` and your OTLP exporter env (e.g., Collector). You’ll get histograms such as:

- `delivery_latency{type=...}`
- `delivered_events{type,status}`
- `published_events{topic}`
- `api_response_latency{endpoint,method,path}`
  Hook up to Grafana/Tempo/etc. as per your stack. ([outpost.hookdeck.com][7])

## 10) Health & introspection

- Health: `GET /api/v1/healthz` = `OK`. ([outpost.hookdeck.com][14])
- List events/destinations/topics via API (and portal) to confirm state. ([outpost.hookdeck.com][11])

# Useful knobs (env/YAML you’ll likely touch)

- **Security & auth:** `AES_ENCRYPTION_SECRET`, `API_KEY`, `API_JWT_SECRET`. ([outpost.hookdeck.com][15])
- **Queues (choose one for runtime & optionally one for publish):** `RABBITMQ_*` / `AWS_SQS_*` / `AZURE_SERVICEBUS_*` / `GCP_PUBSUB_*` (publish variants prefixed with `PUBLISH_...`). ([outpost.hookdeck.com][15])
- **Delivery behavior:** `DELIVERY_MAX_CONCURRENCY`, `DELIVERY_TIMEOUT_SECONDS`, `MAX_RETRY_LIMIT`, `RETRY_INTERVAL_SECONDS`. ([outpost.hookdeck.com][15])
- **Webhook signing:** `DESTINATIONS_WEBHOOK_HEADER_PREFIX`, `...SIGNATURE_ALGORITHM`, `...SIGNATURE_HEADER_TEMPLATE`, `...SIGNATURE_ENCODING`, `...SIGNATURE_CONTENT_TEMPLATE`. ([outpost.hookdeck.com][15])
- **Alerts:** `ALERT_CALLBACK_URL`, `ALERT_CONSECUTIVE_FAILURE_COUNT`, `ALERT_AUTO_DISABLE_DESTINATION`. ([outpost.hookdeck.com][15])
- **Portal:** `PORTAL_REFERER_URL`, `PORTAL_FORCE_THEME`, `PORTAL_LOGO`, `PORTAL_LOGO_DARK`, `PORTAL_BRAND_COLOR`, `PORTAL_DISABLE_OUTPOST_BRANDING`. ([outpost.hookdeck.com][6])
- **Observability:** `OTEL_*`, `LOG_LEVEL`, `AUDIT_LOG`. ([outpost.hookdeck.com][7])

# Optional MQ publishing tests

If you prefer to publish via MQ, push messages (same shape as the Publish API) to your **publish** queue and watch Outpost consume them:

- **RabbitMQ:** set `PUBLISH_RABBITMQ_SERVER_URL`, `PUBLISH_RABBITMQ_EXCHANGE`, `PUBLISH_RABBITMQ_QUEUE`. ([outpost.hookdeck.com][16])
- **SQS:** set `PUBLISH_AWS_SQS_*` (and permissions). ([outpost.hookdeck.com][17])

[1]: https://outpost.hookdeck.com/docs/overview "Outpost Documentation | Outpost"
[2]: https://outpost.hookdeck.com/docs/features/multi-tenant-support "Multi-tenancy | Outpost"
[3]: https://outpost.hookdeck.com/docs/features/topics "Topics | Outpost"
[4]: https://outpost.hookdeck.com/docs/features/publish-events "Publishing Events | Outpost"
[5]: https://outpost.hookdeck.com/docs/features/event-delivery "Delivery & Retries | Outpost"
[6]: https://outpost.hookdeck.com/docs/features/tenant-user-portal "Tenant User Portal | Outpost"
[7]: https://outpost.hookdeck.com/docs/features/opentelemetry "OpenTelemetry | Outpost"
[8]: https://outpost.hookdeck.com/docs/features/logging "Logging | Outpost"
[9]: https://outpost.hookdeck.com/docs/sdks "SDKs | Outpost"
[10]: https://outpost.hookdeck.com/docs/quickstarts/docker "Outpost Quickstart: Docker with RabbitMQ or AWS SQS via LocalStack | Outpost"
[11]: https://outpost.hookdeck.com/docs/api/tenants "Tenants - Outpost API | Outpost"
[12]: https://outpost.hookdeck.com/docs/features/destinations "Destinations | Outpost"
[13]: https://outpost.hookdeck.com/docs/features/alerts "Alerts | Outpost"
[14]: https://outpost.hookdeck.com/docs/api/health "Health - Outpost API | Outpost"
[15]: https://outpost.hookdeck.com/docs/references/configuration "Outpost Configuration | Outpost"
[16]: https://outpost.hookdeck.com/docs/guides/publish-from-rabbitmq "Publish from RabbitMQ | Outpost"
[17]: https://outpost.hookdeck.com/docs/guides/publish-from-sqs "Publish from SQS | Outpost"
