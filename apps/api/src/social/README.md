# Social graph and profile access

All endpoints below require a valid access token.

## Follow relationships
- POST /api/v1/users/:userId/follow — follows a public account immediately; creates a pending request for a private account.
- DELETE /api/v1/users/:userId/follow — unfollows an accepted relationship.
- GET /api/v1/users/:userId/followers — lists up to 50 visible followers.
- GET /api/v1/users/:userId/following — lists up to 50 visible followed accounts.
- GET /api/v1/users/me/follow-requests — lists pending incoming requests, excluding users blocked in either direction.
- POST /api/v1/users/me/follow-requests/:requestId/accept — accepts a request.
- POST /api/v1/users/me/follow-requests/:requestId/decline — declines a request.

## Blocking
- POST /api/v1/users/:userId/block — blocks an active user.
- DELETE /api/v1/users/:userId/block — removes a block created by the authenticated user.
- GET /api/v1/users/me/blocks — lists up to 100 users blocked by the authenticated user.

Blocking cancels pending and accepted follow relationships in both directions. A block in either direction prevents new follows and denies profile visibility, including public profiles. Blocked users are omitted from follow lists and incoming follow requests. Unblocking does not automatically restore prior follows; a new follow action is required.

## Profiles and privacy
- GET /api/v1/users/me/profile — reads the authenticated user's own profile.
- GET /api/v1/users/me/profile/:username — reads another profile after privacy and block authorization.

Accepted follow requests represent active follow relationships. Public follows are stored as accepted relationships without a pending approval step. The profile route is authenticated-only in this iteration.

## Security boundary and remaining work
This repository currently has no feed, post, video, audio, or media read controllers. Every future content-read endpoint must call the same access policy (currently exposed as `canViewPrivateProfile(viewerId, ownerId)`) before returning private-account content. This check also denies access when either user has blocked the other. The profile endpoint alone does not secure future media endpoints.

Report workflows, notification delivery, cursor pagination, anonymous public profile viewing, and automated social-policy tests remain future work.

Review migration SQL and run Prisma validation/generation, API build, and tests in a configured development environment before deployment. Do not apply migrations to production without backup and review.
