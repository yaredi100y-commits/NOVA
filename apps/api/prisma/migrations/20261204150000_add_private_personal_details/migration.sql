ALTER TABLE "users"
  ADD COLUMN "legal_name" VARCHAR(160),
  ADD COLUMN "date_of_birth" DATE,
  ADD COLUMN "country_region" VARCHAR(100);
