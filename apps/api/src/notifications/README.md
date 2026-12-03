# Notifications & Real-time Delivery

All endpoints require a valid access token.

- GET /api/v1/notifications — latest 50 notifications.
- GET /api/v1/notifications/unread-count — unread count.
- PATCH /api/v1/notifications/:notificationId/read — mark one owned notification read.
- PATCH /api/v1/notifications/read-all — mark all read.
- GET /api/v1/notifications/stream — authenticated Server-Sent Events (SSE) stream.

The SSE stream sends `connected`, `notification`, and periodic `heartbeat` events. Clients should connect with an authenticated streaming HTTP request (for example, fetch with an Authorization header) because native EventSource does not support custom authorization headers consistently. Reconnect with bounded exponential backoff and refresh the access token before reconnecting.

## Event types
- `FOLLOWED`, `FOLLOW_REQUEST`, `FOLLOW_REQUEST_ACCEPTED`
- `COMMENT`, `REPLY`, `CONTENT_REACTION`, `COMMENT_REACTION`
- `SYSTEM`

Engagement notifications are created only after the corresponding database write succeeds. Self-notifications are suppressed. Reactions notify on the first reaction record; changing a reaction does not create a new notification.

## Deployment boundaries
The SSE fan-out in this initial implementation is process-local. It works for a single API instance, but notifications created on another API instance will not reach this instance's connected clients. Before horizontal scaling, replace or extend the in-memory fan-out with Redis Pub/Sub or a durable event bus and an outbox pattern. Database notifications remain the source of truth; clients should refetch the notification list after reconnect. This implementation does not provide mobile push, email delivery, preferences, or notification retention jobs.

Notifications are private to their recipient. Do not include secrets, sensitive personal data, or full comment bodies in event payloads.
