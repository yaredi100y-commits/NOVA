# Follow requests and private profiles

Authenticated routes:
- POST /api/v1/users/:userId/follow-requests submits a request to a private profile.
- GET /api/v1/users/me/follow-requests lists pending incoming requests.
- POST /api/v1/users/me/follow-requests/:requestId/accept accepts a request.
- POST /api/v1/users/me/follow-requests/:requestId/decline declines a request.

FollowRequestsService.canViewPrivateProfile(viewerId, ownerId) is the shared authorization predicate for profile and content read handlers. Integrate it into every public profile, feed, media, and content retrieval endpoint before exposing private-account content. Existing public endpoints are not automatically protected by this module. Accepted requests are the follower relationship for this initial stage; unfollow, block, report, and public-account follow flows remain future work.

In a configured development environment, review the SQL migration, then run Prisma migrate deploy and Prisma generate. Do not apply migrations to production without review and backup.