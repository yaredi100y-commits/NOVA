# Secure HLS delivery design (CloudFront)

Status: HLS packaging and API playback authorization are implemented in the current feature branch. Production CDN enforcement and device-level playback remain unverified and are not active until deployment configuration and end-to-end tests are completed.

## Implemented in the feature branch

1. **Packaging**
   - The media worker creates an HLS VOD playlist and six-second transport-stream segments for processed video.
   - A cryptographically random 128-bit AES key is generated per processed video.
   - The playlist references the sibling `encryption.key` object using a relative URI.
   - The worker uploads the playlist, segments, and key under the same per-asset prefix: `processed/{ownerId}/{assetId}/hls/`.
   - The normalized MP4 and thumbnail are also retained as processed outputs.

2. **Playback authorization**
   - The API checks that the content is published VIDEO content, that its author is active, and that the viewer satisfies the content visibility and profile/follow relationship rules.
   - Public content has a guest playback route. Followers-only and private content require the applicable authenticated access checks.
   - The API issues CloudFront custom-policy signed cookies scoped to the single asset HLS prefix.
   - The same cookie policy covers the playlist, segment objects, and `encryption.key`; the current implementation does not expose a separate key endpoint.
   - The default cookie lifetime is 300 seconds. `HLS_PLAYBACK_COOKIE_TTL_SECONDS` can override it within the configured 60–900 second range.
   - Signed cookies are bearer credentials: changing a creator's 18+ setting does not revoke cookies already issued. Those cookies remain usable until expiry unless the CDN policy/key is separately revoked. With the current maximum configurable lifetime, that residual access window can be up to 15 minutes.
   - The mobile client requests playback credentials and supplies the cookie header to the HLS player, with credential renewal logic.

## Required production deployment configuration (not yet verified)

- A real CloudFront distribution with the intended private S3-compatible origin.
- A CloudFront trusted key group containing the public key matching the API signing private key.
- API configuration: `CDN_BASE_URL`, `CDN_KEY_PAIR_ID`, and `CDN_PRIVATE_KEY`.
- A private origin policy that denies direct public reads and allows origin access only through the intended CloudFront origin access mechanism.
- HTTPS-only viewer access, correct HLS MIME types, and cache behavior appropriate for encrypted media.
- Verification that signed cookies are required for every playlist, segment, and key request and that one asset's cookie cannot access another asset.

The application storage adapter uses authenticated S3-compatible API credentials, but application code alone does not prove the deployed bucket policy or origin access configuration. No live CloudFront distribution, production secrets, DNS/domain, or origin policy has been verified. Do not describe CDN protection as active until these deployment checks pass.

## Cache and restriction-change behavior

- The public feed response now uses `Cache-Control: private, no-store` so shared caches do not retain public-feed entries after a creator enables the 18+ restriction.
- Playback authorization endpoints already use `Cache-Control: private, no-store`.
- This does not revoke CloudFront cookies that were issued before the setting changed. Existing cookies remain valid until their signed-policy expiry; immediate revocation is not provided by the current signed-cookie design. Keep this limitation explicit until a tested revocation mechanism is deployed.

## Security boundary and limitations

AES-128 HLS encryption plus narrowly scoped signed cookies helps restrict access to media objects. It is not DRM and cannot prevent screen recording or capture of decrypted playback. Full DRM requires a separate license service and platform integration, including Widevine on Android and FairPlay on Apple platforms.

The current key object is protected by the same CloudFront signed-cookie resource scope as the playlist and segments. This design is acceptable only if the origin is private and direct origin reads are denied. A separate authenticated key endpoint is a possible future hardening option, but it is not part of the current implementation and must not be described as implemented.

## Acceptance tests and remaining verification

- [x] API authorization permits guest playback for eligible public content.
- [x] API authorization denies guest playback for followers-only and private content.
- [x] API authorization checks accepted follower access for followers-only content.
- [x] Signed-cookie policy is scoped to the declared per-asset HLS prefix (unit test).
- [x] Invalid playlist/prefix combinations are rejected before signing (unit test).
- [ ] Confirm the actual CloudFront distribution denies requests without a valid signed cookie.
- [ ] Confirm a cookie for asset A cannot retrieve asset B from the deployed CDN.
- [ ] Confirm direct origin/bucket access is denied.
- [ ] Confirm cookie expiry and renewal against a real CDN.
- [ ] Inspect generated playlists in a worker integration test and verify the relative key URI and encrypted segment output.
- [ ] Verify HLS nested playlist, segment, and key requests carry authorization correctly on supported Android and iOS players.
- [ ] Test playback, seeking, pause/resume, app lifecycle, network changes, and fallback on real devices.
- [ ] Verify cleanup removes the playlist, segments, key object, MP4, and thumbnail idempotently.

CloudFront, DNS/domain, LiveKit, FCM, SMTP/email, and advertising integrations remain deferred to the later combined service-configuration phase.