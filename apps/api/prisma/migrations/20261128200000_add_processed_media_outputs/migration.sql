ALTER TABLE "media_assets"
  ADD COLUMN "processed_object_key" VARCHAR(512),
  ADD COLUMN "processed_mime_type" VARCHAR(120);

CREATE UNIQUE INDEX "media_assets_processed_object_key_key"
  ON "media_assets"("processed_object_key");
