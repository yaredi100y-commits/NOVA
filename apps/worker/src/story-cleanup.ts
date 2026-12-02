import type { Pool } from 'pg';

const BATCH_SIZE = 100;

/**
 * Removes expired Story records and their cascading StoryView rows.
 * MediaAsset rows and stored objects are deliberately retained here: a separate
 * reference-aware media-retention pass must prove they are unreferenced before
 * deleting any object from storage.
 */
export async function cleanupExpiredStories(
  database: Pool,
  now = new Date(),
): Promise<number> {
  const candidates = await database.query<{ id: string }>(
    `SELECT id
       FROM stories
      WHERE expires_at <= $1
      ORDER BY expires_at ASC
      LIMIT $2`,
    [now, BATCH_SIZE],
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

      const removed = await client.query(
        `DELETE FROM stories
          WHERE id = $1 AND expires_at <= $2`,
        [candidate.id, now],
      );
      if ((removed.rowCount ?? 0) > 0) cleaned += 1;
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
