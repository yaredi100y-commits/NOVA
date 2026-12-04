ALTER TYPE "AccountType" RENAME TO "AccountType_legacy";

CREATE TYPE "AccountType" AS ENUM (
  'PERSONAL',
  'ARTIST',
  'CREATOR',
  'BUSINESS'
);

ALTER TABLE "profiles"
  ALTER COLUMN "account_type" DROP DEFAULT;

ALTER TABLE "profiles"
  ALTER COLUMN "account_type" TYPE "AccountType"
  USING (
    CASE "account_type"::text
      WHEN 'PUBLISHER' THEN 'CREATOR'
      WHEN 'ADVERTISER' THEN 'BUSINESS'
      ELSE "account_type"::text
    END
  )::"AccountType";

ALTER TABLE "profiles"
  ALTER COLUMN "account_type" SET DEFAULT 'PERSONAL'::"AccountType";

DROP TYPE "AccountType_legacy";
