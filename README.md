# NOVA

NOVA is a global entertainment and information platform for Android, iOS, and the web.

## Product areas

- Home: a mixed content feed
- Watch: short- and long-form video
- Discover: news, articles, and search
- Listen: podcasts and audio
- Community: profiles, follows, comments, and reactions
- Creator Studio: publishing, scheduling, analytics, and sponsorship tools
- Profile: account settings, privacy, saved content, and subscriptions

## Technology direction

- Mobile: Flutter (Android and iOS)
- Web: Next.js and TypeScript
- API: NestJS and TypeScript
- Database: PostgreSQL
- Supporting infrastructure: Redis, object storage, background workers, media processing, and CDN

## Architecture principles

NOVA will begin as a modular monolith with independently scalable background workers. The system will use documented APIs, automated testing, CI/CD, observability, secure secrets management, and regular backups.

## Advertising and monetization

Advertising is the primary monetization stream, supported by NOVA-managed direct campaigns and suitable advertising-network integrations. Premium subscriptions and other commercial services are secondary.

Advertising must enforce consent, age-appropriate eligibility, brand safety, frequency limits, budget controls, fraud prevention, and transparent financial reporting. NOVA will not use behavioral ad profiling for users under 18; contextual advertising must comply with applicable laws and platform policies.

## Development status

This repository is the starting point for the NOVA engineering project. Product specifications and backlog items will be implemented incrementally and verified through tests and staging deployments.

## Security

Never commit passwords, API keys, access tokens, signing keys, or production secrets. Use environment variables and a managed secrets store. Report security issues privately to the project maintainers.

## Local observability

The API exposes:
- `GET /api/v1/health` — basic process health.
- `GET /api/v1/health/live` — liveness probe.
- `GET /api/v1/health/ready` — readiness probe; returns HTTP 503 unless PostgreSQL and Redis respond.
- `GET /api/v1/health/metrics` — Prometheus metrics for process uptime/memory, HTTP request counts and latency histograms, and BullMQ queue state.

HTTP metrics use bounded route templates and status classes to avoid creating a time series for every user ID or individual status code. The API excludes its own metrics scrape endpoint from request counters.

Prometheus scrapes:
- All API replicas using Docker DNS service discovery.
- PostgreSQL through `postgres-exporter`.
- Redis through `redis-exporter`.
- The media worker through its internal `/metrics` endpoint on port 9464.

The media worker reports process health, memory, configured concurrency, completed/failed jobs, and media queue depth. BullMQ queue state is exposed for media processing and transactional email.

Grafana is provisioned with the NOVA API Overview dashboard and Prometheus datasource. The local Grafana UI is bound to `http://127.0.0.1:3002`; configure `GRAFANA_ADMIN_USER` and a strong `GRAFANA_ADMIN_PASSWORD` before use. Prometheus is bound to `http://127.0.0.1:9090`; these administration interfaces are intentionally not exposed on public interfaces.

Prometheus alert rules cover API scrape failures, sustained 5xx error rate, high p95 latency, PostgreSQL/Redis exporter failures, media worker failure, and a growing media queue backlog. The rules are evaluated by Prometheus; notification delivery still requires a separately configured Alertmanager receiver.

The Compose API healthcheck uses the readiness endpoint. A green container healthcheck, exporter status, or CI build is not proof of production capacity. NOVA's one-million-concurrent-user target still requires representative staging load tests, capacity planning, and production-grade highly available infrastructure.

## Alert notifications (email and WhatsApp)

Prometheus evaluates the NOVA alert rules and Alertmanager routes firing/resolved alerts to both email and the internal WhatsApp delivery bridge. Alertmanager's local UI is bound to `http://127.0.0.1:9093`.

Configure these values in the deployment environment (never commit real values):
- `SMTP_HOST`, `SMTP_PORT`, `SMTP_FROM`, `SMTP_USER`, `SMTP_PASSWORD`, `ALERT_EMAIL_TO` for email delivery.
- `ALERTMANAGER_WEBHOOK_TOKEN` as a long random shared token protecting the internal bridge.
- `WHATSAPP_ACCESS_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`, and `WHATSAPP_RECIPIENT` for Meta WhatsApp Cloud API.
- `WHATSAPP_ALERT_TEMPLATE` and `WHATSAPP_TEMPLATE_LANGUAGE` must match an approved WhatsApp message template. The template must contain one body text parameter for the alert summary.

The WhatsApp bridge is not published to the host; only containers on the private Compose network can reach it. WhatsApp delivery requires a valid Meta Business setup, an approved template, and a recipient allowed by the WhatsApp account. The bridge reports `accepted_by_meta` only after Meta returns a valid `wamid.*` message ID; this confirms API acceptance, not final delivery to the recipient. Final delivery/read status requires a separately configured Meta webhook subscription and must not be inferred from the send response. Email/WhatsApp delivery is not considered production-verified until real credentials are configured and an authorized operations recipient confirms a test alert. Local default values are placeholders and will not deliver messages.\n\nFor the configured template, create and obtain approval for a Utility template named `nova_alert_notification` (or set `WHATSAPP_ALERT_TEMPLATE` to the approved name), language `en_US` (or set `WHATSAPP_TEMPLATE_LANGUAGE`), with exactly one body text placeholder such as: `NOVA operations alert: {{1}}`. The bridge passes the summarized alert as that body parameter. Keep the template concise enough to satisfy Meta's template rules.\n\nThe infrastructure CI runs isolated bridge tests, including authentication, payload-size limits, missing-credential failure, and a mock Meta Graph API request/response. These tests do not contact Meta and do not prove production delivery. To run them locally with Node.js 22 or later: `node --test infra/whatsapp-alert-bridge/server.test.js`.

### Meta WhatsApp Cloud API

NOVA's WhatsApp alert bridge targets Meta Graph API v27.0. Production activation requires the NOVA business administrator to complete Meta's business and phone-number setup, configure a production messaging credential in the deployment secret manager, and obtain approval for the utility alert template configured by `WHATSAPP_ALERT_TEMPLATE`. Keep all credentials out of GitHub and chat. The alert bridge is for operational notifications to an authorized operations recipient, not bulk messaging.
