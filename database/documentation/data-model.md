# WINNA Initial Data Model

The first Prisma schema is intentionally limited to identity foundations.

## Initial entities
- users: authentication identity, lifecycle status, verification timestamps.
- profiles: public-facing profile fields and object-storage keys for avatar/cover media.
- roles and user_roles: foundation for role-based authorization.
- sessions: stores token hashes and lifecycle timestamps, never raw session tokens.
- oauth_accounts: links external provider subjects without storing provider access tokens.
- consent_records: versioned consent decisions and withdrawal timestamps.

## Design rules
- Primary keys use UUIDs.
- Timestamps are stored in UTC using PostgreSQL timestamptz.
- Database constraints enforce uniqueness and relationships.
- Email and username normalized values must be normalized by application logic before persistence.
- Password hashes only; never store plaintext passwords.
- Do not store uploaded media binaries in PostgreSQL. Store object keys and keep objects in private object storage.
- Do not put provider secrets or raw OAuth tokens in this schema.
- Consent records are auditable. Do not overwrite historical decisions; append a new record for a changed decision.
- User deactivation/deletion workflows must be designed with applicable legal retention and erasure requirements before production.

## Not yet implemented
This schema is not the complete WINNA database. Content, social/community, creator, advertising, finance, moderation, analytics, and audit schemas will be added in their own reviewed milestones.

## Migration status
The Prisma schema is committed as the source model. A generated SQL migration and a successful migration against a running PostgreSQL instance are still required before this database foundation can be marked operationally complete.