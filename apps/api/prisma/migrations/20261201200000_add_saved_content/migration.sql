CREATE TABLE "saved_content" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "content_id" UUID NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "saved_content_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "saved_content_user_id_content_id_key"
  ON "saved_content"("user_id", "content_id");

CREATE INDEX "saved_content_user_id_created_at_idx"
  ON "saved_content"("user_id", "created_at");

ALTER TABLE "saved_content"
  ADD CONSTRAINT "saved_content_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "saved_content"
  ADD CONSTRAINT "saved_content_content_id_fkey"
  FOREIGN KEY ("content_id") REFERENCES "content_items"("id")
  ON DELETE CASCADE ON UPDATE CASCADE;
