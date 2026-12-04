CREATE TYPE "CoinTransactionType" AS ENUM ('GIFT_RECEIVED', 'GIFT_SENT', 'ADMIN_ADJUSTMENT', 'PROMOTION_REWARD', 'REVERSAL');

CREATE TABLE "wallet_accounts" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "balance" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "wallet_accounts_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "coin_transactions" (
  "id" UUID NOT NULL,
  "wallet_id" UUID NOT NULL,
  "type" "CoinTransactionType" NOT NULL,
  "amount" INTEGER NOT NULL,
  "balance_after" INTEGER NOT NULL,
  "reference_id" VARCHAR(128),
  "idempotency_key" VARCHAR(128),
  "description" VARCHAR(255),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "coin_transactions_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "coin_transactions_amount_positive" CHECK ("amount" > 0),
  CONSTRAINT "coin_transactions_balance_nonnegative" CHECK ("balance_after" >= 0)
);

CREATE UNIQUE INDEX "wallet_accounts_user_id_key" ON "wallet_accounts"("user_id");
CREATE UNIQUE INDEX "coin_transactions_idempotency_key_key" ON "coin_transactions"("idempotency_key");
CREATE INDEX "coin_transactions_wallet_id_created_at_id_idx" ON "coin_transactions"("wallet_id", "created_at", "id");
CREATE INDEX "coin_transactions_type_created_at_idx" ON "coin_transactions"("type", "created_at");

ALTER TABLE "wallet_accounts" ADD CONSTRAINT "wallet_accounts_user_id_fkey"
  FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "coin_transactions" ADD CONSTRAINT "coin_transactions_wallet_id_fkey"
  FOREIGN KEY ("wallet_id") REFERENCES "wallet_accounts"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
