# WINNA Moderation Foundation

## User endpoints
All endpoints require an active authenticated account.

- `POST /api/v1/moderation/reports` — submit a report.
- `GET /api/v1/moderation/reports/me` — list the signed-in user's submitted reports.

Report target types: `USER`, `POST`, `VIDEO`, `COMMENT`, `AUDIO`, `ARTICLE`.

Reason codes: `SPAM`, `HARASSMENT`, `HATE_OR_DISCRIMINATION`, `IMPERSONATION`, `SCAM_OR_FRAUD`, `COPYRIGHT`, `VIOLENCE_OR_THREATS`, `SEXUAL_CONTENT`, `CHILD_SAFETY`, `MISINFORMATION`, `OTHER`.

For a `USER` report, `targetId` and `targetUserId` must both identify the reported account. Users cannot report their own account. For other target types, `targetId` is an opaque content identifier; content existence cannot yet be checked because those content modules are not implemented.

## Moderator endpoints
Only accounts with server-assigned `MODERATOR` or `ADMINISTRATOR` roles may access:

- `GET /api/v1/moderation/reports/queue`
- `PATCH /api/v1/moderation/reports/:reportId/assign`
- `PATCH /api/v1/moderation/reports/:reportId/decision` — resolve.
- `POST /api/v1/moderation/reports/:reportId/dismiss` — dismiss.

Assignment moves an open report into review. A report assigned to another moderator cannot be taken over or decided by the current moderator. Decisions are limited to open or in-review reports.

## Audit and limitations
Every assignment/review-start and final decision creates a separate moderation action record with actor, action, status transition, optional notes, and timestamp. The API does not expose edit/delete operations for audit records. Database-level append-only permissions/triggers are not yet configured, so strict tamper-proof immutability still requires a database hardening step.

This foundation records reports and human review decisions only. It does not automatically scan content, remove content, suspend accounts, process appeals, or deliver moderator alerts. Those capabilities require the future content, policy enforcement, appeals, and notification/queue integrations. Queue and user report history are currently limited to 50 records and do not yet use cursor pagination. Add rate limiting and duplicate-report abuse controls before public launch.

Moderator and administrator role assignments must be provisioned through trusted administrative operations; no user-facing role assignment route is provided.
