ALTER TABLE "media_assets"
  ADD COLUMN "hls_playlist_object_key" VARCHAR(512),
  ADD COLUMN "hls_encryption_key_object_key" VARCHAR(512),
  ADD COLUMN "hls_object_prefix" VARCHAR(512);

CREATE UNIQUE INDEX "media_assets_hls_playlist_object_key_key"
  ON "media_assets"("hls_playlist_object_key");

CREATE UNIQUE INDEX "media_assets_hls_encryption_key_object_key_key"
  ON "media_assets"("hls_encryption_key_object_key");

CREATE INDEX "media_assets_hls_object_prefix_idx"
  ON "media_assets"("hls_object_prefix");
