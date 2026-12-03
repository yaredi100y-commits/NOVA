ALTER TYPE "MediaAssetStatus" ADD VALUE 'PROCESSING';

ALTER TABLE "media_assets"
  ADD COLUMN "processed_at" TIMESTAMPTZ(6),
  ADD COLUMN "thumbnail_object_key" VARCHAR(512),
  ADD COLUMN "width" INTEGER,
  ADD COLUMN "height" INTEGER,
  ADD COLUMN "duration_seconds" INTEGER,
  ADD COLUMN "processing_error" VARCHAR(500);
