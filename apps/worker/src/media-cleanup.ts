import type { Pool } from 'pg';

export type CleanupAsset = {
  id: string;
  status: 'PENDING' | 'REJECTED';
  object_key: string;
  processed_object_key: string | null;
  thumbnail_object_key: string | null;
  hls_playlist_object_key: string | null;
  hls_encryption_key_object_key: string | null;
  hls_object_prefix: string | null;
};

export type DeleteStoredObject = (key: string) => Promise<void>;

const RETENTION_MS = 7 * 24 * 60 * 60 * 1000;
const BATCH_SIZE = 100;

/**
 * Permanently removes only long-expired PENDING/REJECTED assets.
 * READY media and UPLOADED/PROCESSING assets are deliberately never selected.
 * Storage deletion is idempotent; DB status changes only after every object
 * deletion succeeds, so a retry can safely finish a partially completed run.
 */
export async function cleanupExpiredMedia(
  database: Pool,
  deleteObject: DeleteStoredObject,
  now = new Date(),
  deletePrefix?: (prefix: string) => Promise<void>,
): Promise<number> {
  const cutoff = new Date(now.getTime() - RETENTION_MS);
  const candidates = await database.query<{ id: string }>(
    `SELECT id
       FROM media_assets
      WHERE status IN ('PENDING', 'REJECTED')
        AND updated_at <= $1
      ORDER BY updated_at ASC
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

      const current = await client.query<CleanupAsset>(
        `SELECT id, status, object_key, processed_object_key, thumbnail_object_key, hls_playlist_object_key, hls_encryption_key_object_key, hls_object_prefix
           FROM media_assets
          WHERE id = $1
            AND status IN ('PENDING', 'REJECTED')
            AND updated_at <= $2`,
        [candidate.id, cutoff],
      );
      const asset = current.rows[0];
      if (!asset) continue;

      const keys = [...new Set([
        asset.object_key,
        asset.processed_object_key,
        asset.thumbnail_object_key,
        asset.hls_playlist_object_key,
        asset.hls_encryption_key_object_key,
      ].filter((key): key is string => Boolean(key)))];

      for (const key of keys) await deleteObject(key);
      if (asset.hls_object_prefix) {
        if (!deletePrefix) throw new Error('HLS prefix cleanup is not configured');
        await deletePrefix(asset.hls_object_prefix);
      }

      const updated = await client.query(
        `UPDATE media_assets
            SET status = 'DELETED', updated_at = NOW()
          WHERE id = $1
            AND status IN ('PENDING', 'REJECTED')
            AND updated_at <= $2`,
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
