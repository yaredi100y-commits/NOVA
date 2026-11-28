import { Redis } from 'ioredis';
import { Worker, Job } from 'bullmq';
import { Pool } from 'pg';
import { MediaProcessor } from './media-processor.js';
import { Queue } from 'bullmq';
import { S3Client, DeleteObjectCommand } from '@aws-sdk/client-s3';
import { recoverStalledMedia } from './media-recovery.js';
import { cleanupExpiredMedia } from './media-cleanup.js';

const connection = new Redis(process.env.REDIS_URL ?? 'redis://127.0.0.1:6379', {
  maxRetriesPerRequest: null,
});
const database = new Pool({ connectionString: process.env.DATABASE_URL, max: 5 });
const processor = new MediaProcessor(database);
const recoveryQueue = new Queue('media-processing', { connection });
const storageBucket = process.env.S3_BUCKET ?? '';
const storageClient = new S3Client({
  region: process.env.S3_REGION ?? 'auto',
  endpoint: process.env.S3_ENDPOINT || undefined,
  forcePathStyle: process.env.S3_FORCE_PATH_STYLE !== 'false',
  credentials: {
    accessKeyId: process.env.S3_ACCESS_KEY_ID ?? '',
    secretAccessKey: process.env.S3_SECRET_ACCESS_KEY ?? '',
  },
});
async function deleteStoredMediaObject(key: string) {
  if (!storageBucket || !key || key.startsWith('/') || key.includes('..')) {
    throw new Error('Refusing unsafe media object deletion');
  }
  await storageClient.send(new DeleteObjectCommand({ Bucket: storageBucket, Key: key }));
}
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
  clearInterval(cleanupTimer);
  await worker.close();
  await recoveryQueue.close();
  storageClient.destroy();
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

const cleanupTimer = setInterval(() => {
  void cleanupExpiredMedia(database, deleteStoredMediaObject).then(count => {
    if (count > 0) process.stdout.write(JSON.stringify({ event: 'media_cleanup_completed', count }) + '\\n');
  }).catch(error => {
    process.stderr.write(JSON.stringify({ event: 'media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
  });
}, 60 * 60 * 1000);
cleanupTimer.unref();
void cleanupExpiredMedia(database, deleteStoredMediaObject).catch(error => {
  process.stderr.write(JSON.stringify({ event: 'media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
});
