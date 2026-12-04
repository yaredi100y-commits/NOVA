# WINNA Comments & Reactions

All routes require a valid access token.

## Content engagement
- `GET /api/v1/content/:contentId/engagement` — total active comments, per-type reaction counts and the current user's reaction.
- `PUT /api/v1/content/:contentId/reaction` — create or change the current user's reaction.
- `DELETE /api/v1/content/:contentId/reaction` — remove the current user's reaction.

Supported reaction types: `LIKE`, `LOVE`, `SUPPORT`, `INSIGHTFUL`, `FUNNY`. Each user has at most one reaction per content item.

## Comments
- `GET /api/v1/content/:contentId/comments?limit=20&cursor=<comment-id>` — root comments with up to 10 replies per root.
- `POST /api/v1/content/:contentId/comments` — create a comment.
- `POST /api/v1/comments/:commentId/replies` — reply to a root comment (one reply level).
- `PATCH /api/v1/comments/:commentId` — edit the author's own active comment.
- `DELETE /api/v1/comments/:commentId` — soft-delete the author's own comment.

## Comment reactions
- `PUT /api/v1/comments/:commentId/reaction`
- `DELETE /api/v1/comments/:commentId/reaction`

## Safeguards and current boundaries
- All reads call the ContentService visibility check, so drafts, archived items, private content, private-profile restrictions and blocks are respected.
- Comments can be disabled per content item using `allowComments: false`.
- Content and comment reactions use unique user/target constraints and upsert, preventing duplicate reactions.
- A user can reply only to a root comment; deeper nesting is intentionally not enabled in this foundation.
- Deleted comments are retained as a placeholder so reply context is not silently broken.
- The existing moderation report API accepts `targetType: COMMENT` and the comment UUID as `targetId`; a report does not automatically hide a comment.
- Counts are computed from database rows; cached or denormalized counters, notification delivery, rate limiting, spam detection, moderation automation, and automated tests are future work.
- Pagination is cursor-based for root comments; replies are currently capped at 10 per root.
