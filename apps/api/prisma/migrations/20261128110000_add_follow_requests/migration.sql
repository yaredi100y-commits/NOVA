CREATE TYPE "FollowRequestStatus" AS ENUM ('PENDING', 'ACCEPTED', 'DECLINED', 'CANCELED');
CREATE TABLE "follow_requests" (
"id" UUID NOT NULL, "sender_id" UUID NOT NULL, "recipient_id" UUID NOT NULL,
"status" "FollowRequestStatus" NOT NULL DEFAULT 'PENDING',
"created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
"updated_at" TIMESTAMPTZ(6) NOT NULL, "responded_at" TIMESTAMPTZ(6),
CONSTRAINT "follow_requests_pkey" PRIMARY KEY ("id"),
CONSTRAINT "follow_requests_sender_id_fkey" FOREIGN KEY ("sender_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
CONSTRAINT "follow_requests_recipient_id_fkey" FOREIGN KEY ("recipient_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "follow_requests_sender_id_recipient_id_key" ON "follow_requests"("sender_id","recipient_id");
CREATE INDEX "follow_requests_recipient_id_status_created_at_idx" ON "follow_requests"("recipient_id","status","created_at");
CREATE INDEX "follow_requests_sender_id_status_created_at_idx" ON "follow_requests"("sender_id","status","created_at");