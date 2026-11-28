CREATE TYPE "ModerationTargetType" AS ENUM ('USER', 'POST', 'VIDEO', 'COMMENT', 'AUDIO', 'ARTICLE');
CREATE TYPE "ModerationReportReason" AS ENUM ('SPAM', 'HARASSMENT', 'HATE_OR_DISCRIMINATION', 'IMPERSONATION', 'SCAM_OR_FRAUD', 'COPYRIGHT', 'VIOLENCE_OR_THREATS', 'SEXUAL_CONTENT', 'CHILD_SAFETY', 'MISINFORMATION', 'OTHER');
CREATE TYPE "ModerationReportStatus" AS ENUM ('OPEN', 'IN_REVIEW', 'RESOLVED', 'DISMISSED');
CREATE TYPE "ModerationActionType" AS ENUM ('ASSIGNED', 'REVIEW_STARTED', 'RESOLVED', 'DISMISSED');

CREATE TABLE "moderation_reports" (
  "id" UUID NOT NULL,
  "reporter_id" UUID NOT NULL,
  "target_type" "ModerationTargetType" NOT NULL,
  "target_id" VARCHAR(128) NOT NULL,
  "target_user_id" UUID,
  "reason" "ModerationReportReason" NOT NULL,
  "description" VARCHAR(1000),
  "status" "ModerationReportStatus" NOT NULL DEFAULT 'OPEN',
  "assigned_moderator_id" UUID,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL,
  "resolved_at" TIMESTAMPTZ(6),
  CONSTRAINT "moderation_reports_pkey" PRIMARY KEY ("id")
);

CREATE TABLE "moderation_actions" (
  "id" UUID NOT NULL,
  "report_id" UUID NOT NULL,
  "actor_id" UUID NOT NULL,
  "action" "ModerationActionType" NOT NULL,
  "notes" VARCHAR(1000),
  "from_status" "ModerationReportStatus",
  "to_status" "ModerationReportStatus",
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "moderation_actions_pkey" PRIMARY KEY ("id")
);

CREATE INDEX "moderation_reports_status_created_at_idx" ON "moderation_reports"("status", "created_at");
CREATE INDEX "moderation_reports_reporter_id_created_at_idx" ON "moderation_reports"("reporter_id", "created_at");
CREATE INDEX "moderation_reports_target_type_target_id_idx" ON "moderation_reports"("target_type", "target_id");
CREATE INDEX "moderation_reports_assigned_moderator_id_status_created_at_idx" ON "moderation_reports"("assigned_moderator_id", "status", "created_at");
CREATE INDEX "moderation_actions_report_id_created_at_idx" ON "moderation_actions"("report_id", "created_at");
CREATE INDEX "moderation_actions_actor_id_created_at_idx" ON "moderation_actions"("actor_id", "created_at");

ALTER TABLE "moderation_reports" ADD CONSTRAINT "moderation_reports_reporter_id_fkey"
FOREIGN KEY ("reporter_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "moderation_reports" ADD CONSTRAINT "moderation_reports_target_user_id_fkey"
FOREIGN KEY ("target_user_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "moderation_reports" ADD CONSTRAINT "moderation_reports_assigned_moderator_id_fkey"
FOREIGN KEY ("assigned_moderator_id") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE;
ALTER TABLE "moderation_actions" ADD CONSTRAINT "moderation_actions_report_id_fkey"
FOREIGN KEY ("report_id") REFERENCES "moderation_reports"("id") ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE "moderation_actions" ADD CONSTRAINT "moderation_actions_actor_id_fkey"
FOREIGN KEY ("actor_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
