CREATE TYPE "AgeBand" AS ENUM ('UNDER_18', 'ADULT');

ALTER TABLE "users"
ADD COLUMN "age_band" "AgeBand";

ALTER TABLE "profiles"
ADD COLUMN "is_age_restricted" BOOLEAN NOT NULL DEFAULT FALSE;
