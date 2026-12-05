CREATE TABLE "user_mutes" (
    "id" UUID NOT NULL,
    "muter_id" UUID NOT NULL,
    "muted_id" UUID NOT NULL,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "user_mutes_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "user_mutes_muter_id_muted_id_key"
ON "user_mutes"("muter_id", "muted_id");

CREATE INDEX "user_mutes_muted_id_created_at_idx"
ON "user_mutes"("muted_id", "created_at");

ALTER TABLE "user_mutes"
ADD CONSTRAINT "user_mutes_muter_id_fkey"
FOREIGN KEY ("muter_id") REFERENCES "users"("id")
ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE "user_mutes"
ADD CONSTRAINT "user_mutes_muted_id_fkey"
FOREIGN KEY ("muted_id") REFERENCES "users"("id")
ON DELETE CASCADE ON UPDATE CASCADE;
