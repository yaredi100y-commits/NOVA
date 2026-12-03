# WINNA API Contracts (v1)

Base path: `/api/v1`. The NestJS API global prefix is `/api` and URI version is `v1`.
All requests and responses use JSON unless an endpoint explicitly returns media.

Machine-readable route and field manifest: [`api-contracts-v1.json`](./api-contracts-v1.json). CI checks the documented auth/feed routes against the NestJS controllers and both client implementations; Flutter is shared by Android and iOS.

## Authentication

| Method | Path | Auth | Request | Success |
|---|---|---|---|---|
| POST | `/auth/register` | Public | `email,password,dateOfBirth,termsAccepted,privacyAccepted,displayName,username` | 201; `{ user, message }`; sends email verification code |
| POST | `/auth/verify-email` | Public | `email,code` (six digits) | 201; `{ message, accessToken, refreshToken, tokenType, expiresIn, session }` |
| POST | `/auth/resend-verification` | Public | `email` | 201; generic `{ message }` |
| POST | `/auth/login` | Public | `email,password` | 201; `{ accessToken, refreshToken, tokenType, expiresIn, session }` |
| POST | `/auth/refresh` | Public | `refreshToken` | 201; rotated token pair (no session object) |
| POST | `/auth/logout` | Public | `refreshToken` | 201; `{ message }` |
| POST | `/auth/password/forgot` | Public | `email` | 201; generic `{ message }` |
| POST | `/auth/password/reset` | Public | `email,code,newPassword` | 201; `{ message }` |
| GET | `/auth/me` | Bearer access token | none | 200; `{ userId, roles }` |

Registration rules enforced by API: minimum age 14; password 12–72 characters (maximum 72 UTF-8 bytes); username 3–30 alphanumeric/underscore; terms and privacy consent must both be true. Verification codes expire after 10 minutes and have a five-attempt ceiling. Access tokens last 15 minutes; refresh tokens are rotated and stored hashed server-side.

## Public and authenticated content

| Method | Path | Auth | Query/body | Success |
|---|---|---|---|---|
| GET | `/content/public/feed` | Public | `type?,cursor?,limit?,mode?` | 200; `{ items, nextCursor? }` |
| GET | `/content/feed` | Bearer | `type?,cursor?,limit?,mode?` | 200; `{ items, nextCursor? }` |
| GET | `/content/me` | Bearer | none | 200; content item array |
| GET | `/content/:contentId` | Bearer | none | 200; content item |
| GET | `/content/:contentId/media` | Bearer | none | 200; media object or null |
| GET | `/content/:contentId/download` | Bearer | none | 200; authorized download URL object |
| POST | `/content/:contentId/view` | Bearer | `{ watchedSeconds, completed? }` | 201; recorded view result |

Content item response shape is based on the API presenter: content fields, safe `author` object (including profile displayName, username, avatarUrl and online presence), and `media` delivery object or null. Clients must treat media delivery URLs as opaque HTTPS URLs and must not construct storage object keys.

## Error contract

NestJS validation errors may return `{ statusCode, message, error }`, where `message` can be a string or string array. Clients should preserve the HTTP status and safely render either message form. Expected meanings include 400 invalid input/code, 401 missing/invalid session, 403 permission denied, 404 unavailable resource, 409 conflict, and 429 rate limit. These are guidance; the endpoint's actual status remains authoritative.

## Platform requirements

- Web, Android and iOS use the same v1 routes and DTO field names.
- Web public API origin is configured with `NEXT_PUBLIC_WINNA_API_URL`; server-only admin proxy uses `WINNA_API_URL`.
- Flutter builds use `--dart-define=WINNA_API_BASE_URL=https://api.example.com`.
- No Supabase dependency is part of this contract.
- Keep API changes backward-compatible across all three clients; update this document and client tests when a route or DTO changes.

## Known gaps

The Web public feed and email/password auth are being connected in the Web client. This document does not claim parity for media upload, Inbox/chat, notifications, Watch interactions, live streaming, ads, or creator publishing. Those require separate endpoint-by-endpoint implementation and tests.
