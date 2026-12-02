CREATE TABLE "content_views" (
  "user_id" UUID NOT NULL,
  "content_id" UUID NOT NULL,
  "watched_seconds" INTEGER NOT NULL DEFAULT 0,
  "completed" BOOLEAN NOT NULL DEFAULT FALSE,
  "last_viewed_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "content_views_pkey" PRIMARY KEY ("user_id", "content_id")
);

CREATE INDEX "content_views_user_id_last_viewed_at_idx"
  ON "content_views"("user_id", "last_viewed_at");
CREATE INDEX "content_views_content_id_last_viewed_at_idx"
  ON "content_views"("content_id", "last_viewed_at");

ALTER TABLE "content_views"
  ADD CONSTRAINT "content_views_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "content_views"
  ADD CONSTRAINT "content_views_content_id_fkey"
  FOREIGN KEY ("content_id") REFERENCES "content_items"("id") ON DELETE CASCADE ON UPDATE CASCADE;
