ALTER TABLE "ad_delivery_events" ADD CONSTRAINT "ad_delivery_events_creative_id_fkey"
  FOREIGN KEY ("creative_id") REFERENCES "ad_creatives"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
