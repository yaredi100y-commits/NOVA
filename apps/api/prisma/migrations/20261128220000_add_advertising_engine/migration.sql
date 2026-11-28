CREATE TYPE "AdCampaignStatus" AS ENUM ('DRAFT', 'PENDING_REVIEW', 'APPROVED', 'ACTIVE', 'PAUSED', 'COMPLETED', 'REJECTED');
CREATE TYPE "AdCreativeStatus" AS ENUM ('DRAFT', 'PENDING_REVIEW', 'APPROVED', 'REJECTED', 'ARCHIVED');
CREATE TYPE "AdPlacement" AS ENUM ('FEED', 'VIDEO', 'SEARCH', 'SIDEBAR');
CREATE TYPE "AdDeliveryEventType" AS ENUM ('IMPRESSION', 'CLICK', 'VIEW', 'CONVERSION');
CREATE TYPE "AdPersonalizationMode" AS ENUM ('CONTEXTUAL', 'PERSONALIZED');
CREATE TYPE "AdBudgetTransactionType" AS ENUM ('TOP_UP', 'RESERVATION', 'SPEND', 'REFUND', 'ADJUSTMENT');

CREATE TABLE "ad_campaigns" (
  "id" UUID NOT NULL,
  "advertiser_id" UUID NOT NULL,
  "name" VARCHAR(160) NOT NULL,
  "status" "AdCampaignStatus" NOT NULL DEFAULT 'DRAFT',
  "currency" CHAR(3) NOT NULL DEFAULT 'TZS',
  "total_budget_minor" BIGINT NOT NULL,
  "daily_budget_minor" BIGINT,
  "starts_at" TIMESTAMPTZ(6),
  "ends_at" TIMESTAMPTZ(6),
  "targeting" JSONB NOT NULL DEFAULT '{}',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "ad_campaigns_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ad_campaigns_total_budget_check" CHECK ("total_budget_minor" > 0),
  CONSTRAINT "ad_campaigns_daily_budget_check" CHECK ("daily_budget_minor" IS NULL OR "daily_budget_minor" > 0),
  CONSTRAINT "ad_campaigns_dates_check" CHECK ("ends_at" IS NULL OR "starts_at" IS NULL OR "ends_at" > "starts_at")
);

CREATE TABLE "ad_creatives" (
  "id" UUID NOT NULL,
  "campaign_id" UUID NOT NULL,
  "name" VARCHAR(160) NOT NULL,
  "status" "AdCreativeStatus" NOT NULL DEFAULT 'DRAFT',
  "placement" "AdPlacement" NOT NULL,
  "headline" VARCHAR(120) NOT NULL,
  "body" VARCHAR(500),
  "destination_url" VARCHAR(2048),
  "media_object_key" VARCHAR(512),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  CONSTRAINT "ad_creatives_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "ad_delivery_events" (
  "id" UUID NOT NULL,
  "campaign_id" UUID NOT NULL,
  "creative_id" UUID NOT NULL,
  "viewer_user_id" UUID,
  "event_type" "AdDeliveryEventType" NOT NULL,
  "placement" "AdPlacement" NOT NULL,
  "personalization_mode" "AdPersonalizationMode" NOT NULL DEFAULT 'CONTEXTUAL',
  "charge_minor" BIGINT NOT NULL DEFAULT 0,
  "currency" CHAR(3) NOT NULL DEFAULT 'TZS',
  "idempotency_key" VARCHAR(128) NOT NULL,
  "occurred_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "ad_delivery_events_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ad_delivery_events_charge_check" CHECK ("charge_minor" >= 0)
);

CREATE TABLE "ad_budget_transactions" (
  "id" UUID NOT NULL,
  "campaign_id" UUID NOT NULL,
  "advertiser_id" UUID NOT NULL,
  "type" "AdBudgetTransactionType" NOT NULL,
  "amount_minor" BIGINT NOT NULL,
  "currency" CHAR(3) NOT NULL DEFAULT 'TZS',
  "reference" VARCHAR(128),
  "description" VARCHAR(255),
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "ad_budget_transactions_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "ad_budget_transactions_amount_check" CHECK ("amount_minor" <> 0)
);

CREATE UNIQUE INDEX "ad_delivery_events_idempotency_key_key" ON "ad_delivery_events"("idempotency_key");
CREATE UNIQUE INDEX "ad_budget_transactions_reference_key" ON "ad_budget_transactions"("reference");
CREATE INDEX "ad_campaigns_advertiser_id_status_created_at_idx" ON "ad_campaigns"("advertiser_id", "status", "created_at");
CREATE INDEX "ad_campaigns_status_starts_at_ends_at_idx" ON "ad_campaigns"("status", "starts_at", "ends_at");
CREATE INDEX "ad_creatives_campaign_id_status_idx" ON "ad_creatives"("campaign_id", "status");
CREATE INDEX "ad_creatives_placement_status_idx" ON "ad_creatives"("placement", "status");
CREATE INDEX "ad_delivery_events_campaign_id_event_type_occurred_at_idx" ON "ad_delivery_events"("campaign_id", "event_type", "occurred_at");
CREATE INDEX "ad_delivery_events_creative_id_event_type_occurred_at_idx" ON "ad_delivery_events"("creative_id", "event_type", "occurred_at");
CREATE INDEX "ad_delivery_events_occurred_at_idx" ON "ad_delivery_events"("occurred_at");
CREATE INDEX "ad_budget_transactions_campaign_id_created_at_idx" ON "ad_budget_transactions"("campaign_id", "created_at");
CREATE INDEX "ad_budget_transactions_advertiser_id_created_at_idx" ON "ad_budget_transactions"("advertiser_id", "created_at");

ALTER TABLE "ad_campaigns" ADD CONSTRAINT "ad_campaigns_advertiser_id_fkey"
  FOREIGN KEY ("advertiser_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "ad_creatives" ADD CONSTRAINT "ad_creatives_campaign_id_fkey"
  FOREIGN KEY ("campaign_id") REFERENCES "ad_campaigns"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "ad_delivery_events" ADD CONSTRAINT "ad_delivery_events_campaign_id_fkey"
  FOREIGN KEY ("campaign_id") REFERENCES "ad_campaigns"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "ad_delivery_events" ADD CONSTRAINT "ad_delivery_events_viewer_user_id_fkey"
  FOREIGN KEY ("viewer_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "ad_budget_transactions" ADD CONSTRAINT "ad_budget_transactions_campaign_id_fkey"
  FOREIGN KEY ("campaign_id") REFERENCES "ad_campaigns"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "ad_budget_transactions" ADD CONSTRAINT "ad_budget_transactions_advertiser_id_fkey"
  FOREIGN KEY ("advertiser_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
