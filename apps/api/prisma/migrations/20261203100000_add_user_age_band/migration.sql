DO $$ BEGIN
  CREATE TYPE "AgeBand" AS ENUM ('UNDER_18', 'ADULT');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

ALTER TABLE "users"
ADD COLUMN IF NOT EXISTS "age_band" "AgeBand";
