# WINNA Profile API

Authenticated endpoints for the current user's profile.

- `GET /api/v1/users/me/profile` — returns the signed-in user's profile with short-lived `avatarUrl` and `coverUrl` values; raw storage keys are never returned.
- `PATCH /api/v1/users/me/profile` — updates display name, username, bio, account type, preferred language, and private-profile preference.
- `PUT /api/v1/users/me/profile/avatar` — attaches a READY AVATAR asset using `{ "assetId": "<uuid>" }`.
- `DELETE /api/v1/users/me/profile/avatar` — removes the current avatar reference.
- `PUT /api/v1/users/me/profile/cover` — attaches a READY COVER asset using `{ "assetId": "<uuid>" }`.
- `DELETE /api/v1/users/me/profile/cover` — removes the current cover reference.
- `GET /api/v1/users/me/profile/:username` — returns a profile only when the authenticated viewer is allowed to see it.

## Image upload flow

1. Call `POST /api/v1/media/uploads` with `purpose: "AVATAR"` or `purpose: "COVER"`, an allowed image MIME type, and the exact file size.
2. Upload the bytes to the returned short-lived presigned URL using PUT and every required header.
3. Call `POST /api/v1/media/uploads/:assetId/complete`.
4. Poll `GET /api/v1/media/:assetId` until status is `READY`. A PENDING, UPLOADED, PROCESSING, or REJECTED asset cannot be attached.
5. Call the matching profile PUT endpoint with the asset UUID. The API verifies owner, purpose, and READY status, then stores only the processed object key.

The worker normalizes images and removes EXIF metadata before an asset can become READY. Profile image delivery checks that the key belongs to a READY asset owned by that profile and signs only the processed output. URLs are short-lived; clients should refresh profile data when they expire.

## Rules

- All endpoints require a valid access token.
- Username values are restricted to letters, numbers, and underscores; normalized uniqueness is checked before update and enforced by the database unique constraint.
- Account type is profile classification only. This endpoint never assigns privileged authorization roles.
- Supported language codes: `en`, `sw`, `fr`, `ar`, `es`.
- Raw avatar/cover object keys are not returned by profile endpoints.
- `isPrivate` access is checked for authenticated profile reads. Content/feed endpoints must separately enforce the same privacy and block checks before exposing content.

## Migration

No schema migration is required for profile image linking; it reuses the existing `avatar_object_key`, `cover_object_key`, and media asset fields. Apply all pending media migrations before enabling uploads.
