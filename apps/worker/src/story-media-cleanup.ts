import type { Pool } from 'pg';
import type { DeleteStoredObject } from './media-cleanup.js';

const RETENTION_MS = 14 * 24 * 60 * 60 * 1000;
const BATCH_SIZE = 50;

export type StoryMediaAsset = {
  id: string;
  object_key: string;
  processed_object_key: string | null;
  thumbnail_object_key: string | null;
  hls_object_prefix: string | null;
};

const UNREFERENCED_ASSET_SQL = `
  SELECT ma.id, ma.object_key, ma.processed_object_key, ma.thumbnail_object_key, ma.hls_object_prefix
    FROM media_assets ma
   WHERE ma.id = $1
     AND ma.status = 'READY'
     AND ma.purpose = 'CONTENT'
     AND ma.updated_at <= $2
     AND NOT EXISTS (SELECT 1 FROM stories s WHERE s.media_asset_id = ma.id)
     AND NOT EXISTS (SELECT 1 FROM message_attachments a WHERE a.asset_id = ma.id)
     AND NOT EXISTS (
       SELECT 1 FROM content_items c
        WHERE c.media_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
           OR c.thumbnail_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
     )
     AND NOT EXISTS (
       SELECT 1 FROM profiles p
        WHERE p.avatar_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
           OR p.cover_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
     )
   LIMIT 1
`;

/**
 * Deletes only old READY CONTENT assets that no Story, message attachment,
 * content item, or profile references. A 14-day grace period protects recently
 * uploaded media and abandoned composition flows. Object deletion is idempotent;
 * rows are marked DELETED only after every stored object was removed.
 */
export async function cleanupOrphanedStoryMedia(
  database: Pool,
  deleteObject: DeleteStoredObject,
  now = new Date(),
  deletePrefix?: (prefix: string) => Promise<void>,
): Promise<number> {
  const cutoff = new Date(now.getTime() - RETENTION_MS);
  const candidates = await database.query<{ id: string }>(
    `SELECT ma.id
       FROM media_assets ma
      WHERE ma.status = 'READY'
        AND ma.purpose = 'CONTENT'
        AND ma.updated_at <= $1
        AND NOT EXISTS (SELECT 1 FROM stories s WHERE s.media_asset_id = ma.id)
        AND NOT EXISTS (SELECT 1 FROM message_attachments a WHERE a.asset_id = ma.id)
        AND NOT EXISTS (
          SELECT 1 FROM content_items c
           WHERE c.media_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
              OR c.thumbnail_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
        )
        AND NOT EXISTS (
          SELECT 1 FROM profiles p
           WHERE p.avatar_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
              OR p.cover_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
        )
      ORDER BY ma.updated_at ASC
      LIMIT $2`,
    [cutoff, BATCH_SIZE],
  );

  let cleaned = 0;
  for (const candidate of candidates.rows) {
    const client = await database.connect();
    let locked = false;
    try {
      const lock = await client.query<{ locked: boolean }>(
        'SELECT pg_try_advisory_lock(hashtextextended($1, 0)) AS locked',
        [candidate.id],
      );
      locked = lock.rows[0]?.locked === true;
      if (!locked) continue;

      const current = await client.query<StoryMediaAsset>(
        UNREFERENCED_ASSET_SQL,
        [candidate.id, cutoff],
      );
      const asset = current.rows[0];
      if (!asset) continue;

      const keys = [...new Set([
        asset.object_key,
        asset.processed_object_key,
        asset.thumbnail_object_key,
      ].filter((key): key is string => Boolean(key)))];

      for (const key of keys) await deleteObject(key);
      if (asset.hls_object_prefix) {
        if (!deletePrefix) throw new Error('HLS prefix cleanup is not configured');
        await deletePrefix(asset.hls_object_prefix);
      }

      const updated = await client.query(
        `UPDATE media_assets ma
            SET status = 'DELETED', updated_at = NOW()
          WHERE ma.id = $1
            AND ma.status = 'READY'
            AND ma.purpose = 'CONTENT'
            AND ma.updated_at <= $2
            AND NOT EXISTS (SELECT 1 FROM stories s WHERE s.media_asset_id = ma.id)
            AND NOT EXISTS (SELECT 1 FROM message_attachments a WHERE a.asset_id = ma.id)
            AND NOT EXISTS (
              SELECT 1 FROM content_items c
               WHERE c.media_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
                  OR c.thumbnail_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
            )
            AND NOT EXISTS (
              SELECT 1 FROM profiles p
               WHERE p.avatar_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
                  OR p.cover_object_key IN (ma.object_key, ma.processed_object_key, ma.thumbnail_object_key)
            )`,
        [asset.id, cutoff],
      );
      if ((updated.rowCount ?? 0) > 0) cleaned += 1;
    } finally {
      try {
        if (locked) {
          await client.query(
            'SELECT pg_advisory_unlock(hashtextextended($1, 0))',
            [candidate.id],
          );
        }
      } finally {
        client.release();
      }
    }
  }
  return cleaned;
}
