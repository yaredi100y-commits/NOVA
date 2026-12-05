# WINNA Permanent Account Data Purge Design

## Status and scope

This document defines the safety contract for permanent account-data erasure after the existing 30-day account-deletion grace period. It is a design-only change: it does not delete user data, change account status, or claim that permanent erasure is implemented.

The current account-deletion deadline performs a soft delete (sets `users.deleted_at` and revokes sessions). A completed soft-delete request is not proof that database rows, object-storage media, CDN copies, or backups have been erased.

## Required lifecycle

1. **Request:** An authenticated user confirms the current password and requests deletion.
2. **Grace period:** The account remains usable for 30 days. The user can cancel before the deadline.
3. **Deactivation:** At the deadline, the account is soft-deleted and active sessions are revoked.
4. **Purge eligibility:** A separate purge job is created only after deactivation is verified and the request is still eligible.
5. **Retention classification:** Every data category is classified as erase, anonymize, or retain under an approved retention policy.
6. **Purge execution:** Erase eligible personal data and owned media in bounded, retryable, idempotent batches.
7. **Verification:** Verify database and storage outcomes, record a minimal non-identifying completion receipt, and expose a truthful completion state.

No account should be reported as permanently erased before the verification stage completes.

## Data handling matrix

| Data category | Required handling | Safety constraints |
| --- | --- | --- |
| Profile identity and personal details | Erase or irreversibly anonymize | Remove legal name, date of birth, country/region, email/phone identifiers and profile fields unless a documented retention obligation applies. |
| Avatar, cover, posts, stories and processed media | Erase owned objects and dependent rows | Include originals, processed renditions, thumbnails, HLS playlists, encryption keys and HLS prefixes. Confirm object ownership from database records; never construct deletion keys from untrusted input. |
| Comments, reactions, follows, blocks, views and playlists | Erase or anonymize according to product policy | Preserve other users' records and avoid deleting content owned by another account. |
| Inbox messages and attachments | Apply a documented conversation policy | A sender's deletion must not silently destroy another participant's lawful records or shared conversation context. Decide whether message bodies are removed, replaced with a deleted-account marker, or retained under an approved policy. Remove the deleted user's attachments where ownership permits. |
| Notifications and device tokens | Erase | Remove account-targeted notifications, push tokens and delivery metadata where no retention obligation exists. |
| Wallet, Coins and transaction ledger | Retain required financial evidence; anonymize identity where permitted | Do not cascade-delete wallet transactions or rewrite balances in a way that breaks the ledger. Retention period and accounting requirements must be approved before implementation. |
| Promote / advertising campaigns and spend records | Retain required billing evidence; anonymize personal identifiers where permitted | Campaigns, delivery events and budget transactions have restrictive relations. Do not delete billing evidence or break referential integrity. |
| Security and moderation audit records | Retain the minimum required evidence; pseudonymize where permitted | Avoid retaining unnecessary direct identifiers. Keep an approved retention period and access controls. |
| Live sessions and presence | Erase | End active sessions and remove presence, typing and ephemeral state. |
| Backups, caches, search indexes and third-party processors | Expire or erase under documented controls | Define backup expiry, cache invalidation, index cleanup and processor deletion confirmation. Do not claim immediate backup erasure when backups are immutable or expire on schedule. |

## Required implementation architecture

- Add a durable purge-job record with explicit states such as `QUEUED`, `RUNNING`, `RETRYING`, `COMPLETED`, and `FAILED`; use unique idempotency keys and bounded attempts.
- Keep purge state separate from the existing 30-day `AccountDeletionRequest` state. Soft deletion and physical erasure are distinct lifecycle events.
- Use a transactional outbox or equivalent reliable enqueue pattern so a database commit cannot permanently lose its purge job.
- Process bounded batches with checkpoints. Each step must be safe to retry after partial completion or worker restart.
- Resolve database dependencies before deleting parent rows. Explicitly handle restrictive foreign keys, shared conversations, financial records and audit relations.
- Delete media using verified `MediaAsset` ownership and stored object keys. Remove original, processed, thumbnail and HLS outputs. Treat object-not-found as idempotent success; treat permission/network failures as retryable errors.
- Prevent media from being served once the account is deactivated or purge begins. Invalidate CDN/cache references where supported.
- Keep a minimal purge receipt that does not reintroduce personal identifiers. Record category outcomes, timestamps, policy version and error codes.
- Add an administrative dry-run/report mode before enabling destructive execution.
- Add metrics and alerts for oldest queued job, failed jobs, retry count, and purge duration. Never log passwords, tokens, raw message bodies, or unnecessary personal data.

## Preconditions before destructive code is enabled

- Approve retention periods and legal/accounting requirements for Tanzania and every launch jurisdiction.
- Inventory every Prisma model and foreign-key relation involving `User`, including cascades and `Restrict` relations.
- Inventory object-storage keys, HLS prefixes, CDN behavior, search indexes, push providers and external processors.
- Decide the policy for messages visible to other conversation participants.
- Decide whether user-authored public content is erased, anonymized, or retained with attribution removed.
- Define backup retention and the exact language shown to users about backup expiry.
- Add tests for cancellation/deletion races, duplicate jobs, worker crashes, partial object deletion, missing objects, foreign-key restrictions and retry exhaustion.
- Verify that a purge cannot affect another user's content, financial records, or shared conversation data.

## Acceptance criteria

- The 30-day grace period and cancellation behavior remain unchanged.
- Soft deletion cannot be mistaken for permanent erasure in API responses or UI copy.
- No purge starts for a canceled request, a non-deleted account, or an account whose retention hold blocks deletion.
- Purge operations are idempotent, bounded, observable and recoverable after worker restart.
- Financial and legally required records are retained or anonymized according to an approved policy.
- All owned media derivatives are accounted for; no unrelated/shared media is deleted.
- Completion is reported only after database, storage and configured downstream cleanup checks pass.
- Automated tests cover success, retries, partial failures, race conditions and retention holds.

## Explicit non-goals for this design PR

- No physical database deletion.
- No media object deletion.
- No migration or production data changes.
- No Settings UI wiring.
- No claim of legal compliance or permanent erasure until policy approval and end-to-end verification.
