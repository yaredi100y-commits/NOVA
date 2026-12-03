ALTER TABLE "media_assets"
  ADD COLUMN "cover_at_seconds" DOUBLE PRECISION;

ALTER TABLE "media_assets"
  ADD CONSTRAINT "media_assets_cover_at_seconds_check"
  CHECK ("cover_at_seconds" IS NULL OR "cover_at_seconds" >= 0);
