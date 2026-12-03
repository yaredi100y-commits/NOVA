CREATE TYPE "ConversationType" AS ENUM ('DIRECT', 'GROUP');
CREATE TYPE "MessageAttachmentKind" AS ENUM ('IMAGE', 'VIDEO', 'AUDIO', 'DOCUMENT');

ALTER TABLE "conversations"
  ALTER COLUMN "direct_key" DROP NOT NULL,
  ADD COLUMN "type" "ConversationType" NOT NULL DEFAULT 'DIRECT',
  ADD COLUMN "title" VARCHAR(80);

CREATE INDEX "conversations_type_updated_at_idx" ON "conversations"("type", "updated_at");

CREATE TABLE "message_attachments" (
  "id" UUID NOT NULL,
  "message_id" UUID NOT NULL,
  "asset_id" UUID NOT NULL,
  "kind" "MessageAttachmentKind" NOT NULL,
  "file_name" VARCHAR(255) NOT NULL,
  "mime_type" VARCHAR(120) NOT NULL,
  "size_bytes" BIGINT NOT NULL,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "message_attachments_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "message_attachments_message_id_fkey" FOREIGN KEY ("message_id") REFERENCES "direct_messages"("id") ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT "message_attachments_asset_id_fkey" FOREIGN KEY ("asset_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE INDEX "message_attachments_message_id_created_at_idx" ON "message_attachments"("message_id", "created_at");
CREATE INDEX "message_attachments_asset_id_idx" ON "message_attachments"("asset_id");
