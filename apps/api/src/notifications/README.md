# Notifications

All endpoints require a valid access token.

- GET /api/v1/notifications — returns the latest 50 notifications for the signed-in user.
- GET /api/v1/notifications/unread-count — returns the unread count.
- PATCH /api/v1/notifications/:notificationId/read — marks one owned notification as read.
- PATCH /api/v1/notifications/read-all — marks all notifications for the signed-in user as read.

Notifications are private to their recipient. Actor details are returned as a limited public profile projection. The API currently uses in-app database records; push delivery, email delivery, user notification preferences, retention/cleanup, cursor pagination, and a transactional outbox/queue are future work. Producers should only create notifications after the underlying domain action succeeds. Never include secrets or sensitive personal data in notification body or resource metadata.
