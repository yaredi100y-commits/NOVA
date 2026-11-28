# NOVA Media Storage

This module provides private, owner-scoped uploads through an `ObjectStorageProvider` interface. The current adapter uses the S3 API and supports AWS S3, Cloudflare R2, or MinIO; another provider can be added without changing media lifecycle rules.

## API

All endpoints require a valid access token.

- `POST /api/v1/media/uploads` creates a short-lived upload session and returns a presigned PUT URL.
- `POST /api/v1/media/uploads/:assetId/complete` verifies the stored object's size, MIME metadata, owner metadata, and asset ID.
- `GET /api/v1/media/:assetId/download` returns a short-lived download URL only after the asset reaches `READY`.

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
- An asset is marked `UPLOADED`, not `READY`, after transport verification.

## Required configuration

Set `S3_BUCKET`, `S3_REGION`, `S3_ACCESS_KEY_ID`, and `S3_SECRET_ACCESS_KEY`. Set `S3_ENDPOINT` for S3-compatible services such as R2 or MinIO. Configure bucket CORS to allow PUT/GET from the approved NOVA web/mobile origins and allow the Content-Type, x-amz-meta-owner-id, and x-amz-meta-asset-id request headers. Keep the bucket private and restrict credentials to the required bucket operations.

## Important processing boundary

The supplied MIME type and object metadata are not proof of the file's true contents. The presigned PUT URL remains usable until its expiry even after the completion endpoint is called, so a processing worker must not scan/promote an asset until `expiresAt` has passed. Before changing an asset to `READY`, a separate worker must inspect file signatures, scan for malware, enforce media duration/dimensions/codecs, transcode video/audio, generate thumbnails, and record processing outcomes. The current API intentionally does not expose download URLs for `PENDING` or `UPLOADED` assets. Do not treat `UPLOADED` as publishable media.

Production follow-up work: worker queue/outbox, quarantine lifecycle and cleanup for expired uploads, storage lifecycle policies, per-user quotas and rate limits, image re-encoding, malware scanning, media transcoding, CDN delivery, signed download authorization for public/follower content, audit metrics, and automated tests.
