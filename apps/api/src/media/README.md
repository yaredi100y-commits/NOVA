# WINNA Media Storage

This module provides private, owner-scoped uploads through an `ObjectStorageProvider` interface. The current adapter uses the S3 API and supports AWS S3, Cloudflare R2, or Garage; another provider can be added without changing media lifecycle rules.

## API

All endpoints require a valid access token.

- `POST /api/v1/media/uploads` creates a short-lived upload session and returns a presigned PUT URL.
- `POST /api/v1/media/uploads/:assetId/complete` verifies the stored object's size, MIME metadata, owner metadata, and asset ID, then enqueues processing.
- `GET /api/v1/media/:assetId` returns the authenticated owner's processing status and verified metadata.
- `GET /api/v1/media/:assetId/download` returns a short-lived URL for the normalized output only after the asset reaches `READY`.

Example upload request:

```json
{
  "purpose": "CONTENT",
  "mimeType": "video/mp4",
  "sizeBytes": 52428800,
  "filename": "clip.mp4"
}
```

The client uploads the raw file bytes with HTTP PUT to the returned `uploadUrl`, including every header in `requiredHeaders` (the content type and the two signed ownership metadata headers), then calls the completion endpoint.

## Current safeguards

- Random, server-generated object keys scoped to the authenticated user.
- Private bucket; no public ACL or public object URL is generated.
- MIME allowlist by purpose and size limits: images 10 MB, video 500 MB, audio 100 MB.
- Short-lived signed upload/download URLs (60–900 seconds).
- Completion checks object length, declared content type, and signed metadata.
- A user can complete or request download only for their own asset.
- The database stores object keys and metadata, not binary files.
- An asset is marked `UPLOADED`, not `READY`, after transport verification. The worker transitions it through `PROCESSING` to `READY` or `REJECTED`.

## Required configuration

Set `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, and `S3_SECRET_ACCESS_KEY`. Set `S3_ENDPOINT` for S3-compatible services such as R2 or Garage. For optional CloudFront delivery, configure `CDN_BASE_URL`, `CDN_KEY_PAIR_ID`, and `CDN_PRIVATE_KEY` in the API runtime secret manager. Set all three or leave all three blank; partial configuration fails closed. In environment files, represent private-key line breaks as `\\n`. Configure bucket CORS to allow PUT/GET from the approved WINNA web/mobile origins and allow the Content-Type, x-amz-meta-owner-id, and x-amz-meta-asset-id request headers. Keep the bucket private and restrict credentials to the required bucket operations.

## Processing boundary

The supplied MIME type and object metadata are not proof of the file's true contents. The presigned PUT URL remains usable until its expiry even after completion is called, so the worker waits until `expiresAt` before inspecting the source. The isolated worker checks file signatures, requires a clean ClamAV result, enforces duration/dimension limits, normalizes images, transcodes video/audio, generates thumbnails, and records processing outcomes. Only the separate processed object key is attached to content or returned by the download endpoint. The API does not expose download URLs for `PENDING`, `UPLOADED`, or `PROCESSING` assets. Content delivery prefers short-lived CloudFront signed URLs when all three `CDN_BASE_URL`, `CDN_KEY_PAIR_ID`, and `CDN_PRIVATE_KEY` settings are present; if all are blank it uses short-lived private S3-compatible presigned URLs. Partial CDN configuration fails closed.

The worker requires FFmpeg/FFprobe, ClamAV, Redis, PostgreSQL, and the same private S3-compatible bucket configuration. See `apps/worker/README.md` and `docker-compose.yml`. Apply the media migrations before starting the API or worker.

For CloudFront, configure a private S3 origin with Origin Access Control (OAC), block all public bucket access, and require a trusted key group on the media cache behavior. The API signs only after content-level authorization; CloudFront verifies the signature before serving cached objects. Keep the distribution path layout aligned with the processed object keys and permit only GET/HEAD for media. Store the private signing key in the deployment secret manager, rotate keys through the trusted key group, and never put it in source control. Configure cache behavior to cache immutable processed objects while requiring signed URLs for every viewer request.

Remaining production work: queue outbox/reconciliation, quarantine lifecycle and cleanup for abandoned/rejected uploads, storage lifecycle policies, per-user quotas and rate limits, CDN distribution provisioning and verification, observability, and automated integration tests.

## Local integration environment (Garage)

The repository Compose stack runs Garage as a private, S3-compatible local object store. The single-node Garage configuration is for development and CI smoke tests only; it has no storage redundancy. The credentials below are development-only and must never be reused in a shared or deployed environment.

1. From the repository root, copy `.env.example` to `.env` only if you need to override the local Garage settings. Compose defaults create the private `winna-media` bucket and its access key.
2. Start infrastructure: `docker compose up -d postgres redis garage clamav`.
3. Copy `apps/api/.env.example` to `apps/api/.env`. Keep the S3 endpoint as `http://localhost:3900`, region as `garage`, and use the same development access key and secret as the Compose Garage defaults. The API runs on the host; the worker uses `http://garage:3900` inside Compose.
4. Install API dependencies in `apps/api`, then run `npm run db:migrate:deploy` and `npm run db:generate`.
5. Start the API with `npm run start:dev`.
6. From the repository root, build and start the worker with `docker compose up -d --build media-worker`.
7. Use an authenticated API session to create an upload, PUT the bytes to the returned URL with every required header, and call the completion endpoint. Poll `GET /api/v1/media/:assetId` until it reaches `READY` or `REJECTED`. Confirm the download endpoint is unavailable before `READY` and only returns the processed output after `READY`.

Garage S3 API is available at `http://localhost:3900`. The single-node setup is not production-ready: production storage must use a suitably replicated deployment, secure credentials, private networking and TLS at the edge. A successful Compose startup is infrastructure readiness, not proof of the full upload-to-READY flow; record the API response, worker logs, and final asset status when executing the end-to-end test.
