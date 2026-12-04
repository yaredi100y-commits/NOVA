# WINNA API

WINNA's backend is a real NestJS REST API backed by PostgreSQL (Prisma), Redis/BullMQ, and private S3-compatible object storage.

## Run the complete local stack

From the repository root:

```bash
docker compose up -d --build
docker compose ps
```

Compose runs database migrations once in the `api-migrate` one-shot service, then starts stateless API replicas. Nginx is the only public HTTP ingress and discovers API replica addresses through Docker DNS.

Start one API replica:

```bash
docker compose up -d --build
```

Start three API replicas behind Nginx:

```bash
docker compose up -d --build --scale api=3
docker compose ps
```

API base URL through the load balancer: `http://localhost:8080/api/v1` (override the host port with `WINNA_HTTP_PORT`).

Health check:

```bash
curl http://localhost:8080/api/v1/health
```

The API service is intentionally not published directly to the host. Nginx forwards the client IP and protocol. The API trusts exactly `TRUST_PROXY_HOPS=1` by default in Compose; keep this value aligned with the actual trusted proxy chain and never expose the API container directly to untrusted networks.

The health endpoint confirms that the HTTP process is responding. It is not a substitute for dependency/readiness checks or end-to-end tests.

## Main API routes

- `POST /auth/register`
- `POST /auth/verify-email`
- `POST /auth/login`
- `POST /auth/refresh`
- `POST /auth/logout`
- `GET /auth/me` (Bearer access token required)
- `GET /content/public/feed` (public published content only; no account required; supports `type`, `cursor`, and `limit`)
- `GET /users/me/profile` (Bearer access token required)
- `POST /media/uploads` (Bearer access token required)
- `POST /media/uploads/:assetId/complete` (Bearer access token required)
- `GET /media/:assetId` (Bearer access token required)
- `GET /media/:assetId/download` (Bearer access token required)

- `POST /advertising/campaigns` (active ADVERTISER account; creates a TZS draft campaign)
- `GET /advertising/campaigns` (lists the authenticated advertiser's campaigns)
- `POST /advertising/campaigns/:campaignId/creatives` (adds a draft creative to an owned draft campaign)
- `POST /advertising/campaigns/:campaignId/submit` (submits a campaign with at least one creative for review)
- `POST /advertising/admin/campaigns/:campaignId/review` (PLATFORM_OWNER only; approves or rejects a campaign and its submitted creatives)
- `GET /advertising/campaigns/:campaignId/report` (campaign owner; aggregates recorded delivery events and charges)
- `GET /advertising/campaigns/:campaignId/budget-ledger` (campaign owner; reads the latest 100 ledger entries)

### Advertising Engine foundation

Campaign creation currently supports a fixed TZS currency and bounded, non-sensitive targeting inputs (country codes and language codes). It deliberately does not accept sensitive personal attributes or infer sensitive traits. Campaigns and creatives begin in DRAFT; submission moves a campaign to PENDING_REVIEW. Campaign/creative creation and submission are recorded in the security audit log.

The database includes campaign, creative, delivery-event, and append-only-style budget transaction records. Amounts are stored in integer minor units (BigInt) and serialized as decimal strings by the campaign API to avoid JavaScript precision loss. The ledger schema is not yet connected to a payment provider or a production spend-settlement worker. No real funds are collected and no campaign is eligible for live delivery merely because it has been submitted. Review/approval workflows, payment reconciliation, budget reservation, delivery selection, consent enforcement at the serving edge, frequency caps, fraud controls, and end-to-end delivery tests remain required before launch.


All routes are versioned under `/api/v1`. Request DTOs are validated globally; unknown fields are rejected.

## API request protection

### PostgreSQL connection pool

Prisma uses a bounded connection pool configured through the `DATABASE_URL` query parameters. The local Compose default is `connection_limit=10`, `pool_timeout=10`, and `connect_timeout=10` per API instance. Override the full connection string with `API_DATABASE_URL` when deploying. Pool limits are per process: calculate `API replicas × connection_limit + worker connections + migration/admin connections` and keep the total below PostgreSQL `max_connections`, with capacity reserved for operations. For larger multi-instance production deployments, place a properly sized PgBouncer or managed connection pooler between API instances and PostgreSQL; configure Prisma's pool against the pooler's capacity, not the database's raw maximum. A pool limit does not mean only ten users can be online: excess requests wait for an available database connection and must be measured for latency and queueing under load.

The API uses a Redis-backed, atomic fixed-window rate limiter shared by all API instances. The default policy is 2,000 requests per IP, HTTP method, and route per minute. Authentication requests that include an email are additionally limited by a SHA-256-derived account key; raw email addresses are not stored in Redis keys. Authentication endpoints have stricter route policies: login 10/15 minutes, email verification 10/15 minutes, resend-verification and password-forgot 5/hour, password-reset 5/15 minutes, and refresh/logout 60/minute. Registration permits up to 1,200 requests per IP per minute to accommodate controlled high-volume onboarding while retaining the global ceiling. Exceeded requests receive HTTP 429 and a retry interval. If Redis is unavailable, protected API requests fail closed with HTTP 503 rather than silently bypassing the limiter. The health endpoint is excluded.

The limiter uses Express's resolved client IP. In the Compose topology, Nginx is the only ingress and the API trusts one proxy hop; the API is not host-published. In other environments, set `TRUST_PROXY_HOPS` only to the exact trusted proxy-chain length and prevent direct untrusted access to the API. High-volume public registration should additionally use email verification, bot/challenge controls at the edge, monitoring, and queue-backed email delivery.

## Configuration and security

Docker Compose defaults are for local development only. In production, the API refuses to start unless `JWT_ACCESS_SECRET` and `OTP_HASH_SECRET` are unique secrets of at least 32 bytes, `EMAIL_QUEUE_ENCRYPTION_KEY` is a distinct base64-encoded 32-byte key, PostgreSQL uses a unique password and TLS (`sslmode=require` or stricter), Redis uses TLS (`rediss://`) plus password authentication, and `CORS_ORIGIN` lists explicit trusted origins. Supply all secrets through a secret manager; do not put production secrets in the repository or mobile application. Configure SMTP for email verification and password-reset delivery.

Email verification and password-reset codes are HMAC-hashed before database storage. Before a job enters Redis/BullMQ, the code is encrypted with AES-256-GCM using `EMAIL_QUEUE_ENCRYPTION_KEY`; the worker decrypts it only in memory immediately before sending. The encryption key must be identical across API/worker replicas that process this queue. Rotate it only after pending and delayed transactional-email jobs have been drained or safely re-encrypted, otherwise queued jobs encrypted with the old key cannot be delivered. Generate the key from 32 cryptographically random bytes and base64-encode it. The example value is for local development only.

Never expose PostgreSQL, Redis, ClamAV, or the private object store publicly. Do not reuse the local Compose credentials in staging or production. The bundled single-node Garage service is for local development and CI only; production needs replicated storage, private networking, TLS, backups, and operational monitoring.

## Useful commands

```bash
docker compose logs -f api
docker compose logs -f nginx
docker compose logs -f media-worker
docker compose up -d --scale api=3
docker compose down
```

To inspect migration state from inside the API container:

```bash
docker compose exec api npx prisma migrate status
```

## Integration tests

The API CI starts real PostgreSQL and Redis services plus Mailpit for SMTP capture, applies the checked-in Prisma migrations, starts the compiled NestJS HTTP server, and runs `npm run test:e2e`.

The HTTP integration suite verifies registration, email verification through the captured SMTP message, login/session creation, rejection of unauthenticated and invalid-password requests, JWT-protected profile access, content creation/listing in PostgreSQL, and refresh-token rotation/replay rejection.

Run the integration suite against a running API and Mailpit instance with:

```bash
npm run test:e2e
```

This suite does not yet verify the complete S3 upload-to-READY media flow, advertising delivery, or production deployment. Those require separate end-to-end suites and infrastructure validation before production release.
