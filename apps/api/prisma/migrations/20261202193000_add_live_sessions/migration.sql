CREATE TYPE "LiveSessionStatus" AS ENUM ('LIVE', 'ENDED');

CREATE TABLE "live_sessions" (
  "id" UUID NOT NULL,
  "user_id" UUID NOT NULL,
  "title" VARCHAR(120),
  "status" "LiveSessionStatus" NOT NULL DEFAULT 'LIVE',
  "started_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "ended_at" TIMESTAMPTZ(6),
  CONSTRAINT "live_sessions_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "live_sessions_user_id_fkey"
    FOREIGN KEY ("user_id") REFERENCES "users"("id")
    ON DELETE CASCADE ON UPDATE CASCADE
);

CREATE INDEX "live_sessions_status_started_at_idx"
ON "live_sessions"("status", "started_at");

CREATE INDEX "live_sessions_user_id_status_idx"
ON "live_sessions"("user_id", "status");

CREATE UNIQUE INDEX "live_sessions_one_active_per_user_idx"
ON "live_sessions"("user_id")
WHERE "status" = 'LIVE';
