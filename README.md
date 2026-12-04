# WINNA

WINNA is a global entertainment and information platform for Android, iOS, and the web.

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

WINNA will begin as a modular monolith with independently scalable background workers. The system will use documented APIs, automated testing, CI/CD, observability, secure secrets management, and regular backups.

## Advertising and monetization

Advertising is the primary monetization stream, supported by WINNA-managed direct campaigns and suitable advertising-network integrations. Premium subscriptions and other commercial services are secondary.

Advertising must enforce consent, age-appropriate eligibility, brand safety, frequency limits, budget controls, fraud prevention, and transparent financial reporting. WINNA will not use behavioral ad profiling for users under 18; contextual advertising must comply with applicable laws and platform policies.

## Development status

This repository is the starting point for the WINNA engineering project. Product specifications and backlog items will be implemented incrementally and verified through tests and staging deployments.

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

Grafana is provisioned with the WINNA API Overview dashboard and Prometheus datasource. The local Grafana UI is bound to `http://127.0.0.1:3002`; configure `GRAFANA_ADMIN_USER` and a strong `GRAFANA_ADMIN_PASSWORD` before use. Prometheus is bound to `http://127.0.0.1:9090`; these administration interfaces are intentionally not exposed on public interfaces.

Prometheus alert rules cover API availability, sustained 5xx and elevated 4xx rates, p95 latency, PostgreSQL and Redis availability, exporter/scrape failures, BullMQ queue availability and backlogs (including transactional email), media worker availability, media job failures, and API/media-worker memory thresholds. Alertmanager emails firing and resolved notifications to the configured operations mailbox. These operational signals are not a complete security monitoring system: security-specific events (for example authentication abuse, suspicious account activity, and privileged actions) still require dedicated audit-event instrumentation and detection rules before they can be claimed as covered.

The Compose API healthcheck uses the readiness endpoint. A green container healthcheck, exporter status, or CI build is not proof of production capacity. WINNA's one-million-concurrent-user target still requires representative staging load tests, capacity planning, and production-grade highly available infrastructure.

## Email alert notifications

Prometheus evaluates the WINNA alert rules and Alertmanager sends firing and resolved alerts to the configured operations email address. Alertmanager's local UI is bound to `http://127.0.0.1:9093`.

Configure `SMTP_HOST`, `SMTP_PORT`, `SMTP_REQUIRE_TLS`, `SMTP_FROM`, `SMTP_USER`, `SMTP_PASSWORD`, and `ALERT_EMAIL_TO` in the deployment environment or `.env` file. Use a verified sender and an authorized WINNA operations mailbox. Never commit real credentials.

Alertmanager does not expand these environment placeholders itself. Render its configuration before starting the service:

```bash
python infra/alertmanager/render-config.py
docker compose up -d alertmanager
```

The renderer reads exported environment variables first and then fills missing values from `.env`. It creates `infra/alertmanager/alertmanager.rendered.yml`; this generated file is ignored by Git. Re-run the renderer whenever SMTP settings change, then recreate Alertmanager with `docker compose up -d --force-recreate alertmanager`.

### Local email testing with Mailpit

The Compose file includes Mailpit under the `email-test` profile. It captures test messages locally and does not deliver them to real mailboxes.

1. Copy `.env.example` to `.env`.
2. Keep the local test settings: `SMTP_HOST=mailpit`, `SMTP_PORT=1025`, `SMTP_REQUIRE_TLS=false`, and `SMTP_FROM=alerts@winna.local`.
3. Run `python infra/alertmanager/render-config.py`.
4. Start the local mail catcher and Alertmanager: `docker compose --profile email-test up -d mailpit alertmanager`.
5. Open `http://127.0.0.1:8025` to inspect captured messages.
6. Send a test alert to Alertmanager's v2 API at `http://127.0.0.1:9093/api/v2/alerts`, then allow the configured `group_wait` period (30 seconds) before checking Mailpit.

### Production SMTP verification

Production delivery must be tested with a verified sender domain and a mailbox authorized for WINNA operations. A domain administrator should publish the SMTP provider's exact SPF and DKIM DNS records and configure a DMARC policy before production sending. Do not guess DNS values; use the values supplied by the selected provider.

Store SMTP credentials in the deployment secret manager or protected environment variables, never in Git, source code, chat messages, or CI logs. A designated, authorized adult business administrator should own the provider account, sender-domain verification, mailbox, and credentials.

After those prerequisites are completed, run the one-time delivery check from a trusted deployment environment:

```bash
python infra/alertmanager/test-production-smtp.py
```

The script uses `SMTP_HOST`, `SMTP_PORT`, `SMTP_REQUIRE_TLS`, `SMTP_FROM`, `SMTP_USER`, `SMTP_PASSWORD`, and `ALERT_EMAIL_TO`. With TLS required, it uses STARTTLS and verifies the server certificate. It sends one clearly labelled test email; check the authorized mailbox and its spam/quarantine folder. A server accepting the SMTP message is not by itself proof that it reached the inbox. Confirm receipt before switching Alertmanager from test settings to production settings.

WINNA notifications use email only. WhatsApp alert delivery is not part of the deployment.


## Security telemetry (initial phase)

The API exports bounded-cardinality `winna_security_events_total` counters for authentication login failures (unknown account, invalid password, inactive account) and rate-limit blocks (IP bucket, account bucket). The counters contain no raw email addresses, IP addresses, passwords, OTPs, access tokens, or refresh tokens. Prometheus alerts when aggregate login failures or rate-limit blocks remain elevated.

These are operational aggregate counters held in each API process; they are not a durable, per-user security audit trail and reset when a process restarts. They also do not yet cover privileged account changes, role/permission changes, session revocations, or suspicious account lifecycle events. Those require a restricted, durable audit-event store and explicit instrumentation at each sensitive operation before security coverage can be considered complete. Alert thresholds are initial heuristics and may need tuning to reduce false positives.


### Durable security audit log (initial scope)

The API persists security events in PostgreSQL `security_audit_events`. Initial event coverage includes denied login attempts and rate-limit blocks. The schema stores event type, outcome, bounded reason, optional actor/subject identifiers, explicitly supplied low-sensitivity metadata, and timestamp. It does not store passwords, OTPs, access/refresh tokens, raw request bodies, email addresses, or IP addresses.

Audit rows are append-only through a PostgreSQL trigger that rejects UPDATE and DELETE operations. This is a database safeguard, not protection against a database owner or privileged operator who can alter schema objects. Production access to the table and database credentials must be restricted and audited.

This is not yet a complete security audit system: privileged role/permission changes, admin actions, session revocations, and other sensitive account changes must be instrumented at their mutation points before coverage can be considered comprehensive. No public API endpoint exposes audit records in this phase.
