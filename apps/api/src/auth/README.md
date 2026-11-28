# NOVA Authentication Foundation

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