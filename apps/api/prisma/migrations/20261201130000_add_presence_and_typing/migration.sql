CREATE TABLE "user_presence" (
  "user_id" UUID NOT NULL,
  "last_seen_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "user_presence_pkey" PRIMARY KEY ("user_id"),
  CONSTRAINT "user_presence_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE INDEX "user_presence_last_seen_at_idx" ON "user_presence"("last_seen_at");
CREATE TABLE "typing_indicators" (
  "id" UUID NOT NULL,
  "conversation_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "expires_at" TIMESTAMPTZ(6) NOT NULL,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "typing_indicators_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "typing_indicators_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "conversations"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "typing_indicators_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "typing_indicators_conversation_id_user_id_key" ON "typing_indicators"("conversation_id","user_id");
CREATE INDEX "typing_indicators_conversation_id_expires_at_idx" ON "typing_indicators"("conversation_id","expires_at");
