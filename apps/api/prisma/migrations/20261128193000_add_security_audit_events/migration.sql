CREATE TABLE "security_audit_events" (
  "id" UUID NOT NULL,
  "actor_id" UUID,
  "event_type" VARCHAR(80) NOT NULL,
  "outcome" VARCHAR(20) NOT NULL,
  "reason" VARCHAR(80),
  "subject_id" VARCHAR(128),
  "metadata" JSONB NOT NULL DEFAULT '{}',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "security_audit_events_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "security_audit_events_actor_id_fkey"
    FOREIGN KEY ("actor_id") REFERENCES "users"("id")
    ON DELETE SET NULL ON UPDATE CASCADE
);

CREATE INDEX "security_audit_events_event_type_created_at_idx"
  ON "security_audit_events"("event_type", "created_at");
CREATE INDEX "security_audit_events_actor_id_created_at_idx"
  ON "security_audit_events"("actor_id", "created_at");
CREATE INDEX "security_audit_events_subject_id_created_at_idx"
  ON "security_audit_events"("subject_id", "created_at");

-- Keep audit rows append-only for the application database role.
CREATE FUNCTION nova_prevent_security_audit_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'security audit events are append-only';
END;
$$;

CREATE TRIGGER security_audit_events_no_update
BEFORE UPDATE OR DELETE ON "security_audit_events"
FOR EACH ROW EXECUTE FUNCTION nova_prevent_security_audit_mutation();
