CREATE TYPE "AgeBand" AS ENUM ('UNDER_18', 'ADULT');
ALTER TABLE "users" ADD COLUMN "age_band" "AgeBand";
