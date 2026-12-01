CREATE TYPE "StoryExpiry" AS ENUM ('ONE_DAY', 'ONE_WEEK', 'THREE_MONTHS');

CREATE TABLE "stories" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "media_asset_id" UUID NOT NULL,
  "caption" VARCHAR(500),
  "expiry" "StoryExpiry" NOT NULL DEFAULT 'ONE_DAY',
  "published_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "expires_at" TIMESTAMPTZ(6) NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "stories_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "stories_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "stories_media_asset_id_fkey" FOREIGN KEY ("media_asset_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE UNIQUE INDEX "stories_media_asset_id_key" ON "stories"("media_asset_id");
CREATE INDEX "stories_user_id_expires_at_published_at_idx" ON "stories"("user_id", "expires_at", "published_at");
CREATE INDEX "stories_expires_at_idx" ON "stories"("expires_at");
