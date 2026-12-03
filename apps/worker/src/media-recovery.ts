import type { Pool } from 'pg';
import type { Queue } from 'bullmq';

type RecoverableAsset = { id: string };

export async function recoverStalledMedia(
  database: Pool,
  queue: Queue,
  now = new Date(),
): Promise<number> {
  const staleProcessingBefore = new Date(now.getTime() - 45 * 60 * 1000);
  const result = await database.query<RecoverableAsset>(
    `SELECT id
       FROM media_assets
      WHERE expires_at <= $1
        AND (
          status = 'UPLOADED'
          OR (status = 'PROCESSING' AND updated_at <= $2)
        )
      ORDER BY updated_at ASC
      LIMIT 200`,
    [now, staleProcessingBefore],
  );

  // Hourly deterministic IDs avoid flooding Redis when the recovery scan runs
  // every minute. The worker's PostgreSQL advisory lock prevents concurrent
  // recovery and original jobs from processing the same asset simultaneously.
  const recoveryWindow = Math.floor(now.getTime() / (60 * 60 * 1000));
  let enqueued = 0;
  for (const asset of result.rows) {
    const job = await queue.add(
      'process-media',
      { assetId: asset.id },
      {
        jobId: `recovery-${asset.id}-${recoveryWindow}`,
        attempts: 8,
        backoff: { type: 'exponential', delay: 15_000 },
        removeOnComplete: 1000,
        removeOnFail: 5000,
      },
    );
    if (job) enqueued += 1;
  }
  return enqueued;
}
