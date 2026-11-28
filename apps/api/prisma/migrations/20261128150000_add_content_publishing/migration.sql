CREATE TYPE "ContentType" AS ENUM ('POST', 'ARTICLE', 'VIDEO', 'AUDIO');
CREATE TYPE "ContentStatus" AS ENUM ('DRAFT', 'PUBLISHED', 'ARCHIVED');
CREATE TYPE "ContentVisibility" AS ENUM ('PUBLIC', 'FOLLOWERS', 'PRIVATE');

CREATE TABLE "content_items" (
  "id" UUID NOT NULL,
  "author_id" UUID NOT NULL,
  "type" "ContentType" NOT NULL,
  "status" "ContentStatus" NOT NULL DEFAULT 'DRAFT',
  "visibility" "ContentVisibility" NOT NULL DEFAULT 'PUBLIC',
  "title" VARCHAR(200),
  "body" TEXT,
  "media_object_key" VARCHAR(512),
  "thumbnail_object_key" VARCHAR(512),
  "duration_seconds" INTEGER,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  "published_at" TIMESTAMPTZ(6),
  "archived_at" TIMESTAMPTZ(6),
  CONSTRAINT "content_items_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "content_items_author_id_status_created_at_idx"
  ON "content_items"("author_id", "status", "created_at");
CREATE INDEX "content_items_status_visibility_published_at_id_idx"
  ON "content_items"("status", "visibility", "published_at", "id");
CREATE INDEX "content_items_type_status_published_at_idx"
  ON "content_items"("type", "status", "published_at");

ALTER TABLE "content_items" ADD CONSTRAINT "content_items_author_id_fkey"
FOREIGN KEY ("author_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
