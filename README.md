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

## Email alert notifications

Prometheus evaluates the NOVA alert rules and Alertmanager sends firing and resolved alerts to the configured operations email address. Alertmanager's local UI is bound to `http://127.0.0.1:9093`.

Configure `SMTP_HOST`, `SMTP_PORT`, `SMTP_REQUIRE_TLS`, `SMTP_FROM`, `SMTP_USER`, `SMTP_PASSWORD`, and `ALERT_EMAIL_TO` in the deployment environment or `.env` file. Use a verified sender and an authorized NOVA operations mailbox. Never commit real credentials.

Alertmanager does not expand these environment placeholders itself. Render its configuration before starting the service:

```bash
python infra/alertmanager/render-config.py
docker compose up -d alertmanager
```

The renderer reads exported environment variables first and then fills missing values from `.env`. It creates `infra/alertmanager/alertmanager.rendered.yml` with restrictive file permissions; this generated file is ignored by Git. Re-run the renderer whenever SMTP settings change, then recreate Alertmanager with `docker compose up -d --force-recreate alertmanager`.

### Local email testing with Mailpit

The Compose file includes Mailpit under the `email-test` profile. It captures test messages locally and does not deliver them to real mailboxes.

1. Copy `.env.example` to `.env`.
2. Keep the local test settings: `SMTP_HOST=mailpit`, `SMTP_PORT=1025`, `SMTP_REQUIRE_TLS=false`, and `SMTP_FROM=alerts@nova.local`.
3. Run `python infra/alertmanager/render-config.py`.
4. Start the local mail catcher and Alertmanager: `docker compose --profile email-test up -d mailpit alertmanager`.
5. Open `http://127.0.0.1:8025` to inspect captured messages.
6. Send a test alert to Alertmanager's v2 API at `http://127.0.0.1:9093/api/v2/alerts`, then allow the configured `group_wait` period (30 seconds) before checking Mailpit.

For production, replace the local Mailpit settings with credentials and a verified sender from a real SMTP provider. Do not use the example recipient or local Mailpit for production. A successful configuration check or CI run does not prove delivery; verify a real test message in the authorized operations mailbox before enabling production notifications.

WhatsApp notifications are intentionally deferred until the email alert path is tested and confirmed.
