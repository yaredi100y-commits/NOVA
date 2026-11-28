# NOVA API

NOVA's backend is a real NestJS REST API backed by PostgreSQL (Prisma), Redis/BullMQ, and private S3-compatible object storage.

## Run the complete local stack

From the repository root:

```bash
docker compose up -d --build
docker compose ps
```

The API container applies checked-in Prisma migrations before starting the HTTP server. Docker Compose waits for PostgreSQL, Redis, and Garage health checks before starting the API; the media worker waits for the API health check and ClamAV.

API base URL: `http://localhost:3000/api/v1`

Health check:

```bash
curl http://localhost:3000/api/v1/health
```

The health endpoint confirms that the HTTP process is responding. It is not a substitute for dependency/readiness checks or end-to-end tests.

## Main API routes

- `POST /auth/register`
- `POST /auth/verify-email`
- `POST /auth/login`
- `POST /auth/refresh`
- `POST /auth/logout`
- `GET /auth/me` (Bearer access token required)
- `GET /profile/me` (Bearer access token required)
- `POST /media/uploads` (Bearer access token required)
- `POST /media/uploads/:assetId/complete` (Bearer access token required)
- `GET /media/:assetId` (Bearer access token required)
- `GET /media/:assetId/download` (Bearer access token required)

All routes are versioned under `/api/v1`. Request DTOs are validated globally; unknown fields are rejected.

## Configuration and security

Docker Compose defaults are for local development only. Before deploying, provide unique high-entropy `JWT_ACCESS_SECRET`, `OTP_HASH_SECRET`, database credentials, Redis credentials/TLS, and private object-storage credentials through a secret manager. Configure `CORS_ORIGIN` with explicit trusted web origins. Configure SMTP for email verification and password-reset delivery.

Never expose PostgreSQL, Redis, ClamAV, or the private object store publicly. Do not reuse the local Compose credentials in staging or production. The bundled single-node Garage service is for local development and CI only; production needs replicated storage, private networking, TLS, backups, and operational monitoring.

## Useful commands

```bash
docker compose logs -f api
docker compose logs -f media-worker
docker compose restart api
docker compose down
```

To inspect migration state from inside the API container:

```bash
docker compose exec api npx prisma migrate status
```

## Verification status

CI currently runs API unit/build checks and a separate media-infrastructure smoke test. Starting this Compose stack and receiving a healthy response does not by itself prove registration, authentication, content, advertising, or media upload flows end-to-end. Those flows require authenticated integration tests against the running services before production release.
