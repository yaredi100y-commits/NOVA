# NOVA Content & Publishing Foundation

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
- `GET /api/v1/content/feed?type=VIDEO&limit=20&cursor=<id>` — privacy-filtered published feed. Supported type filters: POST, ARTICLE, VIDEO, AUDIO.
- `GET /api/v1/content/:contentId` — get a published item subject to access rules, or the owner's own draft.
- `PATCH /api/v1/content/:contentId` — update the owner's content.
- `POST /api/v1/content/:contentId/publish` — publish a draft.
- `DELETE /api/v1/content/:contentId` — archive the owner's content (soft delete).

The feed uses cursor pagination and a maximum page size of 50. Because privacy and block rules are applied after candidate retrieval, a page can contain fewer visible items than the requested limit.

## Storage and current limitations
Video/audio fields contain storage object keys only; public URLs are rejected. A secure upload/signing API, storage existence checks, transcoding, thumbnails, CDN delivery, comments, reactions, search indexing, scheduling, analytics, and content moderation enforcement are not included yet. Content report target IDs can now refer to these content item IDs, but a report does not automatically hide or remove an item.

The current feed endpoint requires authentication. Anonymous public content access can be added with a deliberate public API and the same privacy/block checks.
