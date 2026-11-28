# Follow system and private profile access

All endpoints below require a valid access token.

- POST /api/v1/users/:userId/follow — follows a public account immediately; creates a pending request for a private account.
- DELETE /api/v1/users/:userId/follow — unfollows an accepted relationship.
- GET /api/v1/users/:userId/followers — lists up to 50 followers.
- GET /api/v1/users/:userId/following — lists up to 50 accounts followed.
- GET /api/v1/users/me/follow-requests — lists pending incoming requests.
- POST /api/v1/users/me/follow-requests/:requestId/accept — accepts a request.
- POST /api/v1/users/me/follow-requests/:requestId/decline — declines a request.
- GET /api/v1/users/me/profile — reads the authenticated user's own profile.
- GET /api/v1/users/me/profile/:username — reads another profile after privacy authorization.

The public-profile route is authenticated-only in this iteration. It checks the shared `canViewPrivateProfile` authorization predicate before returning profile data. Accepted follow requests represent active follow relationships. Public follows are stored as accepted relationships without a pending approval step.

Important scope: this repository currently has no feed, post, video, audio, or media read controllers. Therefore those future endpoints must call `canViewPrivateProfile(viewerId, ownerId)` (or an equivalent centralized policy) before returning private-account content. This profile endpoint alone does not secure future media endpoints. Block, report, notifications, pagination cursors, and public anonymous profile viewing remain future work.

Review migration SQL and run Prisma validation/generation and tests in a configured development environment before deployment. Do not apply to production without backup and review.
