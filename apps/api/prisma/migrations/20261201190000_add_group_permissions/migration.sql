ALTER TABLE "conversations"
ADD COLUMN "members_can_send_messages" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN "members_can_add_members" BOOLEAN NOT NULL DEFAULT false;
