import { Redis } from 'ioredis';
import { Worker, Job } from 'bullmq';
import { Pool } from 'pg';
import { MediaProcessor } from './media-processor.js';
import { Queue } from 'bullmq';
import { recoverStalledMedia } from './media-recovery.js';

const connection = new Redis(process.env.REDIS_URL ?? 'redis://127.0.0.1:6379', {
  maxRetriesPerRequest: null,
});
const database = new Pool({ connectionString: process.env.DATABASE_URL, max: 5 });
const processor = new MediaProcessor(database);
const recoveryQueue = new Queue('media-processing', { connection });
const concurrency = Math.max(1, Math.min(4, Number(process.env.MEDIA_WORKER_CONCURRENCY ?? 1)));

const worker = new Worker(
  'media-processing',
  async (job: Job<{ assetId: string }>) => {
    if (job.name !== 'process-media' || !job.data?.assetId) {
      throw new Error('Unsupported media processing job');
    }
    await job.updateProgress(5);
    const result = await processor.process(job.data.assetId);
    await job.updateProgress(100);
    return result;
  },
  { connection, concurrency, lockDuration: 30 * 60 * 1000 },
);

worker.on('completed', job => {
  process.stdout.write(JSON.stringify({ event: 'media_job_completed', jobId: job.id }) + '\n');
});
worker.on('failed', (job, error) => {
  process.stderr.write(JSON.stringify({
    event: 'media_job_failed', jobId: job?.id, error: error.message.slice(0, 300),
  }) + '\n');
});
worker.on('error', error => {
  process.stderr.write(JSON.stringify({ event: 'media_worker_error', error: error.message }) + '\n');
});

async function shutdown() {
  clearInterval(recoveryTimer);
  await worker.close();
  await recoveryQueue.close();
  await database.end();
  await connection.quit();
  process.exit(0);
}
process.once('SIGTERM', shutdown);
process.once('SIGINT', shutdown);
const recoveryTimer = setInterval(() => {
  void recoverStalledMedia(database, recoveryQueue).then(count => {
    if (count > 0) process.stdout.write(JSON.stringify({ event: 'media_recovery_enqueued', count }) + '\n');
  }).catch(error => {
    process.stderr.write(JSON.stringify({ event: 'media_recovery_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown recovery error' }) + '\n');
  });
}, 60_000);
recoveryTimer.unref();
void recoverStalledMedia(database, recoveryQueue).catch(error => {
  process.stderr.write(JSON.stringify({ event: 'media_recovery_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown recovery error' }) + '\n');
});
process.stdout.write(JSON.stringify({ event: 'media_worker_started', concurrency }) + '\n');
