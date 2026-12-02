CREATE TABLE "device_push_tokens" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "token" VARCHAR(4096) NOT NULL,
  "platform" VARCHAR(16) NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  "last_seen_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "device_push_tokens_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "device_push_tokens_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "device_push_tokens_token_key" ON "device_push_tokens"("token");
CREATE INDEX "device_push_tokens_user_id_last_seen_at_idx" ON "device_push_tokens"("user_id", "last_seen_at");
