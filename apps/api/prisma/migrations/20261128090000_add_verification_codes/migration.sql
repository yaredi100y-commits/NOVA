CREATE TYPE "VerificationPurpose" AS ENUM ('EMAIL_VERIFICATION', 'PASSWORD_RESET');

CREATE TABLE "verification_codes" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "purpose" "VerificationPurpose" NOT NULL,
  "code_hash" VARCHAR(64) NOT NULL,
  "expires_at" TIMESTAMPTZ(6) NOT NULL,
  "consumed_at" TIMESTAMPTZ(6),
  "attempts" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "verification_codes_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "verification_codes_user_id_fkey"
    FOREIGN KEY ("user_id") REFERENCES "users"("id")
    ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "verification_codes_user_id_purpose_created_at_idx"
  ON "verification_codes"("user_id", "purpose", "created_at");
CREATE INDEX "verification_codes_expires_at_idx"
  ON "verification_codes"("expires_at");
