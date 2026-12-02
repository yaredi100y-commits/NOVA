CREATE TABLE "content_shares" (
    "id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "content_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "content_shares_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "content_shares_content_id_created_at_idx"
    ON "content_shares"("content_id", "created_at");

CREATE INDEX "content_shares_user_id_created_at_idx"
    ON "content_shares"("user_id", "created_at");

ALTER TABLE "content_shares"
    ADD CONSTRAINT "content_shares_user_id_fkey"
    FOREIGN KEY ("user_id") REFERENCES "users"("id")
    ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "content_shares"
    ADD CONSTRAINT "content_shares_content_id_fkey"
    FOREIGN KEY ("content_id") REFERENCES "content_items"("id")
    ON DELETE CASCADE ON UPDATE CASCADE;
