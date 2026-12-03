# Secure HLS delivery design (CloudFront)

Status: approved architecture direction; implementation not yet complete.

## Existing repository capabilities

- The API already has an optional CloudFront signed-URL helper for individual objects.
- The media worker currently emits one processed MP4 per video.
- Media objects are stored in a private S3-compatible bucket.
- Watch currently initializes `VideoPlayerController.networkUrl` with a media URL and no playback authorization headers.
- Media cleanup currently deletes the original, processed MP4, and thumbnail keys.

The current CloudFront helper is not sufficient for HLS by itself: an HLS player requests a playlist plus many segment objects and an encryption-key URI. Signing only the playlist does not authorize its relative child resources.

## Target architecture

1. **Packaging**
   - Keep the normalized MP4 as a fallback during rollout.
   - Generate an HLS VOD playlist and segmented renditions for each processed video.
   - Start with a compatibility rendition and add adaptive renditions only after worker capacity and quality tests.
   - Use AES-128 segment encryption with a cryptographically random per-asset key.
   - Never upload the raw encryption key as a public object. Store it in private storage and expose it only through an authorization endpoint.
   - Store the HLS playlist key, HLS asset prefix, and encryption-key reference in the database.

2. **Private origin and CloudFront**
   - Keep the S3 bucket private; CloudFront is the only delivery edge.
   - Configure CloudFront Origin Access Control (OAC) and a trusted key group.
   - Use a short-lived CloudFront custom-policy signed-cookie set scoped to one asset prefix, so the manifest, every segment, and the key endpoint are all covered.
   - Do not rely on signing only the master playlist URL.
   - Set restrictive cache policies: immutable media segments may be cached; authorization/key responses must not be shared across viewers.
   - Configure HTTPS-only viewer access and appropriate HLS MIME types.

3. **Playback authorization**
   - Add a playback-ticket endpoint that checks content status, publication state, visibility, follower relationship, blocks, and owner access.
   - Preserve guest playback for public content; a guest receives a short-lived ticket with the same public-content checks.
   - Issue narrowly scoped CloudFront signed cookies with a short expiry.
   - Add a key endpoint that revalidates the playback ticket and returns the AES-128 key with private/no-store cache headers.
   - Deny expired, revoked, malformed, or asset-mismatched tickets.
   - Never return S3 credentials or permanent object URLs to clients.

4. **Mobile player**
   - Request a playback ticket before initializing HLS.
   - Pass the required authorization headers/cookies to manifest, segment, and key requests using the supported player integration.
   - Use HLS on Android/iOS only after platform playback and seek tests pass.
   - Retain MP4 fallback until HLS is verified on supported devices and network conditions.

5. **Lifecycle and cleanup**
   - Delete the HLS playlist, all rendition/segment objects, and the encrypted key object when a rejected/expired asset is cleaned up.
   - Make cleanup idempotent and safe to retry.
   - Avoid exposing HLS object keys in public feed responses.

## Required configuration and operational prerequisites

- A real CloudFront distribution with the private S3 origin and OAC.
- A CloudFront trusted key group containing the public key corresponding to the API signing private key.
- API secrets: CDN base URL, key-pair ID, and private key.
- A private origin bucket policy that denies direct public reads.
- Worker ffmpeg build with HLS muxing support.
- TLS, CORS, cache policy, and error-response configuration verified on the actual distribution.

No real CloudFront distribution or production secrets have been verified/configured yet. Do not claim CDN protection is active until deployment configuration and end-to-end tests are complete.

## Security boundary

AES-128 HLS encryption and signed delivery URLs/cookies reduce unauthorized access and casual file extraction. They do not prevent screen recording or guarantee that a determined client cannot capture decrypted playback. Full DRM requires a separate license service and platform integration (Widevine on Android and FairPlay on Apple platforms); do not label this implementation DRM.

## Acceptance tests

- Public guest can play published PUBLIC content with an unexpired ticket.
- Guest cannot play FOLLOWERS or PRIVATE content.
- Authenticated follower can play FOLLOWERS content; non-follower cannot.
- Blocked users and unpublished/archived content are denied.
- Expired or asset-mismatched ticket cannot fetch playlist, segments, or key.
- A valid cookie authorizes all objects under only the target asset prefix, not another asset.
- The key endpoint returns no-store responses and never exposes the key in logs.
- Worker emits a valid playlist, segment set, and encrypted key reference.
- Cleanup removes every HLS object and is retry-safe.
- Android and iOS playback, seeking, pause/resume, lifecycle, and fallback are tested on real devices.
