CREATE TABLE "playlists" (
  "id" UUID NOT NULL,
  "owner_id" UUID NOT NULL,
  "name" VARCHAR(80) NOT NULL,
  "description" VARCHAR(500),
  "visibility" "ContentVisibility" NOT NULL DEFAULT 'PRIVATE',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,

  CONSTRAINT "playlists_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "playlist_items" (
  "id" UUID NOT NULL,
  "playlist_id" UUID NOT NULL,
  "content_id" UUID NOT NULL,
  "position" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "playlist_items_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "playlist_items_playlist_id_content_id_key"
  ON "playlist_items"("playlist_id", "content_id");
CREATE INDEX "playlists_owner_id_updated_at_idx"
  ON "playlists"("owner_id", "updated_at");
CREATE INDEX "playlist_items_playlist_id_position_created_at_idx"
  ON "playlist_items"("playlist_id", "position", "created_at");

ALTER TABLE "playlists"
  ADD CONSTRAINT "playlists_owner_id_fkey"
  FOREIGN KEY ("owner_id") REFERENCES "users"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "playlist_items"
  ADD CONSTRAINT "playlist_items_playlist_id_fkey"
  FOREIGN KEY ("playlist_id") REFERENCES "playlists"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "playlist_items"
  ADD CONSTRAINT "playlist_items_content_id_fkey"
  FOREIGN KEY ("content_id") REFERENCES "content_items"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
