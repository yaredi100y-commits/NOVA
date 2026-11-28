CREATE TYPE "NotificationType" AS ENUM ('FOLLOWED', 'FOLLOW_REQUEST', 'FOLLOW_REQUEST_ACCEPTED', 'SYSTEM');

CREATE TABLE "notifications" (
  "id" UUID NOT NULL,
  "recipient_id" UUID NOT NULL,
  "actor_id" UUID,
  "type" "NotificationType" NOT NULL,
  "title" VARCHAR(160) NOT NULL,
  "body" VARCHAR(500) NOT NULL,
  "resource_type" VARCHAR(40),
  "resource_id" VARCHAR(128),
  "read_at" TIMESTAMPTZ(6),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "notifications_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "notifications_recipient_id_fkey" FOREIGN KEY ("recipient_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "notifications_actor_id_fkey" FOREIGN KEY ("actor_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE INDEX "notifications_recipient_id_read_at_created_at_idx" ON "notifications"("recipient_id", "read_at", "created_at");
CREATE INDEX "notifications_actor_id_created_at_idx" ON "notifications"("actor_id", "created_at");