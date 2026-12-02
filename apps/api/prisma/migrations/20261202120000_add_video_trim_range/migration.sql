ALTER TABLE "media_assets"
  ADD COLUMN "trim_start_seconds" DOUBLE PRECISION,
  ADD COLUMN "trim_end_seconds" DOUBLE PRECISION;

ALTER TABLE "media_assets"
  ADD CONSTRAINT "media_assets_trim_range_check"
  CHECK (
    ("trim_start_seconds" IS NULL AND "trim_end_seconds" IS NULL)
    OR (
      "trim_start_seconds" IS NOT NULL
      AND "trim_end_seconds" IS NOT NULL
      AND "trim_start_seconds" >= 0
      AND "trim_end_seconds" > "trim_start_seconds"
      AND "trim_end_seconds" - "trim_start_seconds" >= 1
    )
  );
