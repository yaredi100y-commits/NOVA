# WINNA Authentication Foundation

## Implemented in this foundation
- Registration DTO validation.
- Email normalization and duplicate-account checks.
- bcrypt password hashing (12 rounds).
- New accounts begin in PENDING state.
- Login rejects unverified/inactive accounts.
- Short-lived signed access token (15 minutes).
- Cryptographically random refresh token; only its SHA-256 hash is stored in the session table.
- Session expiry persisted in PostgreSQL.

## Required before production
- Email verification issuance, delivery, expiry, one-time consumption, and resend throttling.
- Refresh-token rotation and replay detection.
- Logout and all-session revocation endpoints.
- Authentication guard and verified JWT strategy for protected routes.
- Role/permission guard and resource-level authorization tests.
- Login/registration rate limits, abuse detection, and generic responses that do not disclose account existence.
- Password reset flow and security notifications.
- OAuth/OIDC provider integration with PKCE/state validation.
- Security review, integration tests, and successful database migration.

Do not expose these endpoints publicly until the outstanding controls and tests are completed. Never commit real JWT secrets or provider credentials.

## Email verification and password reset added
- Six-digit codes are generated using a cryptographically secure random generator.
- Codes expire after 10 minutes and are stored as HMAC-SHA256 hashes using OTP_HASH_SECRET.
- Previous unconsumed codes are invalidated when a new code is issued.
- Verification attempts are limited to five per issued code.
- Email verification activates a pending account.
- Password reset invalidates existing sessions after changing the password.
- SMTP delivery uses SMTP_HOST, SMTP_PORT, SMTP_SECURE, SMTP_USER, SMTP_PASSWORD, and SMTP_FROM.
- API routes: POST /api/v1/auth/verify-email, /resend-verification, /password/forgot, and /password/reset.

## Remaining security work
- Add distributed rate limiting and abuse controls to registration, resend, login, and password reset.
- Add a transactional outbox/retry mechanism for reliable email delivery.
- Add refresh-token rotation/replay detection and logout endpoints.
- Add concurrency-focused tests for OTP consumption and session revocation.
- Configure production SMTP and unique high-entropy JWT_ACCESS_SECRET and OTP_HASH_SECRET values outside source control.
- Generate Prisma Client, apply the migration, run build/lint/unit/integration tests, and perform security review.


## Refresh tokens, logout, and authorization
- POST /api/v1/auth/refresh rotates the refresh token by atomically replacing its stored hash. Concurrent reuse of the same token is rejected.
- POST /api/v1/auth/logout revokes the session matching the supplied refresh token.
- GET /api/v1/auth/me requires a valid Bearer access token.
- JwtAuthGuard validates signature, issuer, audience, token expiry, and active user status, then loads role codes from the database.
- Roles decorator and RolesGuard support role-based endpoint restrictions. Apply both JwtAuthGuard and RolesGuard to protected role-specific routes.
- Privileged roles must only be assigned through trusted administrative workflows.

## Known limitations
- Refresh-token family/replay detection across a previously rotated token is not yet implemented.
- Existing access tokens remain valid until their 15-minute expiry after logout; short access-token lifetime limits this window.
- Rate limiting, transactional email outbox, test coverage, and security review remain outstanding.
- Run Prisma generation, migrations, build, lint, and tests before deployment.


## System role catalog and privileged access
- Migration `20261128210000_seed_system_roles` inserts the canonical `MEMBER`, `MODERATOR`, `ADMINISTRATOR`, and `PLATFORM_OWNER` role definitions idempotently.
- This migration creates role definitions only. It does not assign any role to any account and does not create a privileged user.
- `PLATFORM_OWNER` is the highest-trust role. It must only be provisioned through a controlled, operator-approved bootstrap procedure after verifying the intended account out-of-band; never through public registration or a public self-service endpoint.
- Role assignment/revocation endpoints are intentionally not exposed yet. They require a separate authorization design, transactionally recorded audit events, anti-escalation rules, protection for the last platform owner, and integration tests.
- `JwtAuthGuard` reloads role codes from PostgreSQL for each authenticated request, so role changes take effect on the next request without trusting role claims supplied by the client.


### Controlled first Platform Owner bootstrap
- Script: `npm run db:bootstrap-platform-owner` (run from `apps/api` only by an authorized deployment/database operator).
- It requires `WINNA_BOOTSTRAP_OWNER_USER_ID` for an existing account and the explicit confirmation value `WINNA_BOOTSTRAP_CONFIRM=GRANT_PLATFORM_OWNER`.
- The target must be ACTIVE, not deleted, and have a verified email. The script serializes attempts with a PostgreSQL advisory transaction lock, refuses if any Platform Owner already exists, and writes the role assignment plus a durable audit event in one transaction.
- It never creates an account, accepts an email/password, exposes an HTTP endpoint, or prints credentials. It is intentionally one-time; subsequent owner changes require a separately reviewed administrative workflow.
- Example environment setup (do not place values in source control): set `WINNA_BOOTSTRAP_OWNER_USER_ID` to the approved account UUID and `WINNA_BOOTSTRAP_CONFIRM` to the exact confirmation string, then run the command. Do not share database credentials or deployment secrets in chat.
- CI checks the script syntax only; the privileged operation is not executed in CI and has not been run against production.


## Platform Owner role management API

The Admin API is restricted to authenticated users with the live database role
`PLATFORM_OWNER`. It exposes:

- `GET /admin/roles` — list the canonical role catalog.
- `GET /admin/users/:userId/roles` — inspect roles for an active account.
- `POST /admin/users/:userId/roles` — assign one manageable role using
  `{ "roleCode": "MEMBER|MODERATOR|ADMINISTRATOR" }`.
- `DELETE /admin/users/:userId/roles` — revoke one manageable role using the
  same body.

The API deliberately does not assign or revoke `PLATFORM_OWNER`; that role is
provisioned only by the controlled one-time bootstrap procedure. This makes
the last Platform Owner impossible to remove through these endpoints. Operators
cannot change their own roles. Targets must be active, non-deleted accounts.
Role mutation and its append-only security audit event commit in one
Serializable transaction. Duplicate assignment and missing revocation return
conflict/not-found responses. This API is not yet a complete admin dashboard,
and production deployment still requires migration/application verification
and security review.


## Admin dashboard API

The Platform Owner-only dashboard exposes aggregate operational statistics:

- `GET /admin/dashboard/overview` — user, content, moderation, media-processing,
  and 30-day security-audit totals.
- `GET /admin/dashboard/users` — account totals grouped by account status.
- `GET /admin/dashboard/content` — content totals grouped by status and type.
- `GET /admin/dashboard/moderation` — report totals grouped by workflow status.

These endpoints return aggregate counts only; they do not return emails, phone
numbers, access tokens, or individual account records. The overview explicitly
marks advertising as `NOT_IMPLEMENTED`: the current Prisma schema does not yet
contain campaign, impression, click, billing, or ad-delivery models, so no
advertising performance is fabricated. Dashboard values are live database
aggregates, not cached analytics. Production-scale dashboards will require
query monitoring, caching/materialized aggregates, and authorization review.
