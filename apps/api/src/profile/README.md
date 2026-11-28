# NOVA Profile API

Authenticated endpoints for the current user's profile.

- `GET /api/v1/users/me/profile` — returns the signed-in user's profile.
- `PATCH /api/v1/users/me/profile` — updates display name, username, bio, account type, preferred language, and private-profile preference.

## Rules

- Both endpoints require a valid access token.
- Username values are restricted to letters, numbers, and underscores; normalized uniqueness is checked before update and enforced by the database unique constraint.
- Account type is profile classification only. This endpoint never assigns privileged authorization roles.
- Supported language codes: `en`, `sw`, `fr`, `ar`, `es`.
- Avatar and cover object keys are returned for the owner's profile but cannot be changed through this endpoint. A storage upload/signing flow and ownership validation must be implemented before enabling those mutations.
- `isPrivate` stores the user's profile privacy preference. Enforcement on public profile/feed endpoints is a separate required step before treating private profiles as fully protected.

## Migration

Apply `20261128103000_add_profile_preferences` after the existing profile migration using the normal Prisma migration deployment process.
