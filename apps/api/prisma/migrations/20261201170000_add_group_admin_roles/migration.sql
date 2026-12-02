CREATE TYPE "ConversationRole" AS ENUM ('ADMIN', 'MEMBER');

ALTER TABLE "conversation_participants"
ADD COLUMN "role" "ConversationRole" NOT NULL DEFAULT 'MEMBER';
