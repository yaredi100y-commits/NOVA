ALTER TABLE "content_items" ADD COLUMN "allow_comments" BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TYPE "CommentStatus" AS ENUM ('ACTIVE', 'HIDDEN', 'DELETED');
CREATE TYPE "ReactionType" AS ENUM ('LIKE', 'LOVE', 'SUPPORT', 'INSIGHTFUL', 'FUNNY');

CREATE TABLE "comments" (
  "id" UUID NOT NULL,
  "content_id" UUID NOT NULL,
  "author_id" UUID NOT NULL,
  "parent_id" UUID,
  "body" VARCHAR(2000) NOT NULL,
  "status" "CommentStatus" NOT NULL DEFAULT 'ACTIVE',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  "deleted_at" TIMESTAMPTZ(6),
  CONSTRAINT "comments_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "content_reactions" (
  "id" UUID NOT NULL,
  "content_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "type" "ReactionType" NOT NULL DEFAULT 'LIKE',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "content_reactions_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "comment_reactions" (
  "id" UUID NOT NULL,
  "comment_id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "type" "ReactionType" NOT NULL DEFAULT 'LIKE',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "comment_reactions_pkey" PRIMARY KEY ("id")
);

CREATE UNIQUE INDEX "content_reactions_content_id_user_id_key" ON "content_reactions"("content_id", "user_id");
CREATE INDEX "content_reactions_content_id_type_idx" ON "content_reactions"("content_id", "type");
CREATE INDEX "content_reactions_user_id_created_at_idx" ON "content_reactions"("user_id", "created_at");
CREATE UNIQUE INDEX "comment_reactions_comment_id_user_id_key" ON "comment_reactions"("comment_id", "user_id");
CREATE INDEX "comment_reactions_comment_id_type_idx" ON "comment_reactions"("comment_id", "type");
CREATE INDEX "comment_reactions_user_id_created_at_idx" ON "comment_reactions"("user_id", "created_at");
CREATE INDEX "comments_content_id_parent_id_status_created_at_idx" ON "comments"("content_id", "parent_id", "status", "created_at");
CREATE INDEX "comments_author_id_created_at_idx" ON "comments"("author_id", "created_at");
CREATE INDEX "comments_parent_id_status_created_at_idx" ON "comments"("parent_id", "status", "created_at");

ALTER TABLE "comments" ADD CONSTRAINT "comments_content_id_fkey" FOREIGN KEY ("content_id") REFERENCES "content_items"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comments" ADD CONSTRAINT "comments_author_id_fkey" FOREIGN KEY ("author_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comments" ADD CONSTRAINT "comments_parent_id_fkey" FOREIGN KEY ("parent_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "content_reactions" ADD CONSTRAINT "content_reactions_content_id_fkey" FOREIGN KEY ("content_id") REFERENCES "content_items"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "content_reactions" ADD CONSTRAINT "content_reactions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_reactions" ADD CONSTRAINT "comment_reactions_comment_id_fkey" FOREIGN KEY ("comment_id") REFERENCES "comments"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "comment_reactions" ADD CONSTRAINT "comment_reactions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
