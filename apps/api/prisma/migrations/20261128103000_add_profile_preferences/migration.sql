ALTER TABLE "profiles"
  ADD COLUMN "preferred_language" VARCHAR(5) NOT NULL DEFAULT 'en',
  ADD COLUMN "is_private" BOOLEAN NOT NULL DEFAULT false;
