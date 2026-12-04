# WINNA Media Processing Worker

The worker consumes the Redis/BullMQ media-processing queue. It runs separately from the HTTP API so CPU-intensive media work can scale independently.

## Lifecycle

1. The API verifies upload length, content type, and signed ownership metadata.
2. The API marks the asset UPLOADED and enqueues a delayed job for after the signed PUT URL expires.
3. The worker marks the asset PROCESSING, downloads the private source, and checks its actual file signature.
4. ClamAV scans the source. A clean verdict is required; scanner outages are retried and never treated as clean.
5. Images are orientation-corrected, metadata-stripped, normalized to WebP, and given a WebP thumbnail.
6. Videos are probed, checked against duration/dimension limits, transcoded to H.264/AAC MP4, and given a JPEG thumbnail.
7. Audio is probed and transcoded to AAC/M4A.
8. Normalized output is written to a separate private object key. The source upload is not overwritten.
9. The asset becomes READY only after the processed output and metadata are saved. Invalid or infected assets become REJECTED.

## Services

- PostgreSQL with all WINNA media migrations applied.
- Redis 6.2+ for BullMQ.
- Private S3-compatible object storage (Garage for local Compose/CI; AWS S3 or Cloudflare R2 for hosted deployments).
- ClamAV daemon reachable on TCP port 3310.
- FFmpeg and FFprobe (included in the worker Docker image).

Configure variables using .env.example. Set ClamAV StreamMaxLength and MaxFileSize above the maximum upload size (currently 500 MiB), and MaxScanSize above that limit. Keep the ClamAV port private; it must not be exposed to the public internet.

## Local run

```bash
cd apps/worker
npm install
npm run build
npm start
```

## Security and operations

- Processing waits for the signed upload URL to expire, preventing a still-valid PUT URL from replacing the source while it is being inspected.
- Client filenames and MIME declarations are not trusted; file signatures are checked independently.
- The scanner must return a clean result. An unavailable scanner blocks publication.
- FFmpeg and image decoding run only in the isolated worker container. Apply CPU, memory, disk and execution-time limits in production.
- The original source remains private. Content references only the processed object key.
- The worker uses deterministic output keys so retries can safely replace incomplete outputs.
- CDN authorization, profile image integration, stale-upload cleanup, queue monitoring and automated integration tests remain follow-up work.
