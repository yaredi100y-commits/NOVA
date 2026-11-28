# NOVA Media Storage

This module provides private, owner-scoped uploads through an `ObjectStorageProvider` interface. The current adapter uses the S3 API and supports AWS S3, Cloudflare R2, or MinIO; another provider can be added without changing media lifecycle rules.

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

Set `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, and `S3_SECRET_ACCESS_KEY`. Set `S3_ENDPOINT` for S3-compatible services such as R2 or MinIO. Configure bucket CORS to allow PUT/GET from the approved NOVA web/mobile origins and allow the Content-Type, x-amz-meta-owner-id, and x-amz-meta-asset-id request headers. Keep the bucket private and restrict credentials to the required bucket operations.

## Processing boundary

The supplied MIME type and object metadata are not proof of the file's true contents. The presigned PUT URL remains usable until its expiry even after completion is called, so the worker waits until `expiresAt` before inspecting the source. The isolated worker checks file signatures, requires a clean ClamAV result, enforces duration/dimension limits, normalizes images, transcodes video/audio, generates thumbnails, and records processing outcomes. Only the separate processed object key is attached to content or returned by the download endpoint. The API does not expose download URLs for `PENDING`, `UPLOADED`, or `PROCESSING` assets.

The worker requires FFmpeg/FFprobe, ClamAV, Redis, PostgreSQL, and the same private S3-compatible bucket configuration. See `apps/worker/README.md` and `docker-compose.yml`. Apply the media migrations before starting the API or worker.

Remaining production work: queue outbox/reconciliation, quarantine lifecycle and cleanup for abandoned/rejected uploads, storage lifecycle policies, per-user quotas and rate limits, CDN delivery with public/follower authorization, observability, and automated integration tests.
