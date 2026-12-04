# WINNA Content & Publishing Foundation

All routes require an authenticated, active account.

## Supported content
- `POST`: text post; requires a non-empty body.
- `ARTICLE`: long-form text; requires title and body.
- `VIDEO`: media object reference; requires `mediaObjectKey`.
- `AUDIO`: media object reference; requires `mediaObjectKey`.

Visibility:
- `PUBLIC`: available to authenticated users unless the author's profile privacy or a block prevents access.
- `FOLLOWERS`: requires an accepted follow relationship.
- `PRIVATE`: author only.

## Routes
- `POST /api/v1/content` — create a draft; pass `publish: true` to publish immediately.
- `GET /api/v1/content/me` — list the current user's non-archived content.
- `GET /api/v1/content/feed?type=VIDEO&limit=20&cursor=<id>` — privacy-filtered published feed. Supported type filters: POST, ARTICLE, VIDEO, AUDIO. Media-bearing items include short-lived signed `media` URLs; verified profile avatars are returned as signed `author.profile.avatarUrl` values. Raw content-media and avatar object keys are omitted from these response representations.
- `GET /api/v1/content/:contentId` — get a published item subject to access rules, or the owner's own draft.
- `GET /api/v1/content/:contentId/media` — obtain short-lived signed URLs for the verified processed media and optional thumbnail. The route first applies the same content visibility, private-profile, and block checks as the content detail route. Responses use `Cache-Control: private, no-store`.
- `PATCH /api/v1/content/:contentId` — update the owner's content.
- `POST /api/v1/content/:contentId/publish` — publish a draft.
- `DELETE /api/v1/content/:contentId` — archive the owner's content (soft delete).

The feed uses cursor pagination and a maximum page size of 50. Because privacy and block rules are applied after candidate retrieval, a page can contain fewer visible items than the requested limit.

## Storage and current limitations
Video/audio fields contain storage object keys only; public URLs are rejected. The media delivery endpoint signs only READY processed outputs owned by the content author; original uploads and raw storage keys are not returned. Signed URLs default to a 300-second lifetime, configurable with `MEDIA_DOWNLOAD_URL_TTL_SECONDS` (60–900 seconds). A CDN integration, adaptive streaming/HLS, cache invalidation, comments/reactions at scale, search indexing, scheduling, analytics, and automatic moderation enforcement remain future work. Content report target IDs can now refer to these content item IDs, but a report does not automatically hide or remove an item.

The current feed endpoint requires authentication. Anonymous public content access can be added with a deliberate public API and the same privacy/block checks. Signed URLs are bearer credentials until expiry; clients should not persist or publicly redistribute them and should request fresh URLs when they expire. CDN signing is optional and falls back to private object-storage presigned URLs only when all CDN settings are absent.
