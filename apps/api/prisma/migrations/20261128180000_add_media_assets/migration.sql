CREATE TYPE "MediaPurpose" AS ENUM ('AVATAR', 'COVER', 'CONTENT', 'THUMBNAIL');
CREATE TYPE "MediaAssetStatus" AS ENUM ('PENDING', 'UPLOADED', 'READY', 'REJECTED', 'DELETED');

CREATE TABLE "media_assets" (
  "id" UUID NOT NULL,
  "owner_id" UUID NOT NULL,
  "purpose" "MediaPurpose" NOT NULL,
  "status" "MediaAssetStatus" NOT NULL DEFAULT 'PENDING',
  "object_key" VARCHAR(512) NOT NULL,
  "original_filename" VARCHAR(255),
  "mime_type" VARCHAR(120) NOT NULL,
  "size_bytes" BIGINT NOT NULL,
  "expires_at" TIMESTAMPTZ(6) NOT NULL,
  "verified_at" TIMESTAMPTZ(6),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "media_assets_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "media_assets_object_key_key" ON "media_assets"("object_key");
CREATE INDEX "media_assets_owner_id_status_created_at_idx" ON "media_assets"("owner_id", "status", "created_at");
CREATE INDEX "media_assets_status_expires_at_idx" ON "media_assets"("status", "expires_at");

ALTER TABLE "media_assets"
ADD CONSTRAINT "media_assets_owner_id_fkey"
FOREIGN KEY ("owner_id") REFERENCES "users"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
