ALTER TABLE "user_presence"
ADD COLUMN "is_online" BOOLEAN NOT NULL DEFAULT false;

CREATE INDEX "user_presence_is_online_last_seen_at_idx"
ON "user_presence"("is_online", "last_seen_at");
