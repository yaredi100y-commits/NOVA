CREATE TABLE "message_receipts" (
  "id" UUID NOT NULL,
  "message_id" UUID NOT NULL,
  "recipient_id" UUID NOT NULL,
  "delivered_at" TIMESTAMPTZ(6),
  "read_at" TIMESTAMPTZ(6),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "message_receipts_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "message_receipts_message_id_fkey" FOREIGN KEY ("message_id") REFERENCES "direct_messages"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "message_receipts_recipient_id_fkey" FOREIGN KEY ("recipient_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE
);
CREATE UNIQUE INDEX "message_receipts_message_id_recipient_id_key" ON "message_receipts"("message_id", "recipient_id");
CREATE INDEX "message_receipts_recipient_id_delivered_at_read_at_idx" ON "message_receipts"("recipient_id", "delivered_at", "read_at");
