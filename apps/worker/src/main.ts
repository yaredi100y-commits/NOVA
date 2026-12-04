import { createServer } from 'node:http';
import { Redis } from 'ioredis';
import { Worker, Job } from 'bullmq';
import { Pool } from 'pg';
import { MediaProcessor } from './media-processor.js';
import { Queue } from 'bullmq';
import { S3Client, DeleteObjectCommand, DeleteObjectsCommand, ListObjectsV2Command } from '@aws-sdk/client-s3';
import { recoverStalledMedia } from './media-recovery.js';
import { cleanupExpiredMedia } from './media-cleanup.js';
import { cleanupExpiredStories } from './story-cleanup.js';
import { cleanupOrphanedStoryMedia } from './story-media-cleanup.js';

const connection = new Redis(process.env.REDIS_URL ?? 'redis://127.0.0.1:6379', {
  maxRetriesPerRequest: null,
});
const database = new Pool({ connectionString: process.env.DATABASE_URL, max: 5 });
const processor = new MediaProcessor(database);
const recoveryQueue = new Queue('media-processing', { connection });
const storageBucket = process.env.S3_BUCKET ?? '';
let completedJobs = 0;
let failedJobs = 0;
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
async function deleteStoredMediaPrefix(prefix: string) {
  const parts = prefix.split('/').filter(Boolean);
  if (!storageBucket || !prefix.startsWith('processed/') || !prefix.endsWith('/')
    || parts.some(part => part === '.' || part === '..') || !prefix.includes('/hls/')) {
    throw new Error('Refusing unsafe HLS prefix deletion');
  }
  let continuationToken: string | undefined;
  do {
    const page = await storageClient.send(new ListObjectsV2Command({
      Bucket: storageBucket, Prefix: prefix, ContinuationToken: continuationToken,
    }));
    const keys = (page.Contents ?? []).flatMap(item => item.Key ? [{ Key: item.Key }] : []);
    if (keys.length) {
      const deleted = await storageClient.send(new DeleteObjectsCommand({
        Bucket: storageBucket, Delete: { Objects: keys, Quiet: true },
      }));
      if (deleted.Errors?.length) {
        throw new Error('One or more HLS objects could not be deleted');
      }
    }
    continuationToken = page.IsTruncated ? page.NextContinuationToken : undefined;
  } while (continuationToken);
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
  completedJobs += 1;
  process.stdout.write(JSON.stringify({ event: 'media_job_completed', jobId: job.id }) + '\n');
});
worker.on('failed', (job, error) => {
  failedJobs += 1;
  process.stderr.write(JSON.stringify({
    event: 'media_job_failed', jobId: job?.id, error: error.message.slice(0, 300),
  }) + '\n');
});

const metricsServer = createServer((request, response) => {
  if (request.url !== '/metrics') {
    response.writeHead(404).end();
    return;
  }
  void recoveryQueue.getJobCounts('waiting', 'active', 'completed', 'failed', 'delayed', 'paused').then(counts => {
    const memory = process.memoryUsage();
    const lines = [
      '# HELP winna_media_worker_up Media worker process is running',
      '# TYPE winna_media_worker_up gauge',
      'winna_media_worker_up 1',
      '# HELP winna_media_worker_concurrency Configured media worker concurrency',
      '# TYPE winna_media_worker_concurrency gauge',
      `winna_media_worker_concurrency ${concurrency}`,
      '# HELP winna_media_worker_uptime_seconds Media worker uptime in seconds',
      '# TYPE winna_media_worker_uptime_seconds gauge',
      `winna_media_worker_uptime_seconds ${process.uptime()}`,
      '# HELP winna_media_worker_resident_memory_bytes Media worker resident memory',
      '# TYPE winna_media_worker_resident_memory_bytes gauge',
      `winna_media_worker_resident_memory_bytes ${memory.rss}`,
      '# HELP winna_media_jobs_completed_total Media jobs completed since process start',
      '# TYPE winna_media_jobs_completed_total counter',
      `winna_media_jobs_completed_total ${completedJobs}`,
      '# HELP winna_media_jobs_failed_total Media jobs failed since process start',
      '# TYPE winna_media_jobs_failed_total counter',
      `winna_media_jobs_failed_total ${failedJobs}`,
      '# HELP winna_bullmq_jobs Number of media jobs by queue state',
      '# TYPE winna_bullmq_jobs gauge',
      ...Object.entries(counts).map(([state, count]) => `winna_bullmq_jobs{queue="media-processing",state="${state}"} ${count}`),
    ];
    response.writeHead(200, { 'content-type': 'text/plain; version=0.0.4; charset=utf-8' });
    response.end(lines.join(String.fromCharCode(10)) + String.fromCharCode(10));
  }).catch(() => {
    response.writeHead(503).end();
  });
});
metricsServer.listen(Number(process.env.METRICS_PORT ?? 9464), '0.0.0.0');
worker.on('error', error => {
  process.stderr.write(JSON.stringify({ event: 'media_worker_error', error: error.message }) + '\n');
});

async function shutdown() {
  clearInterval(recoveryTimer);
  clearInterval(cleanupTimer);
  clearInterval(storyMediaCleanupTimer);
  await new Promise<void>(resolve => metricsServer.close(() => resolve()));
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
  void cleanupExpiredMedia(database, deleteStoredMediaObject, new Date(), deleteStoredMediaPrefix).then(count => {
    if (count > 0) process.stdout.write(JSON.stringify({ event: 'media_cleanup_completed', count }) + '\\n');
  }).catch(error => {
    process.stderr.write(JSON.stringify({ event: 'media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
  });
}, 60 * 60 * 1000);
cleanupTimer.unref();
void cleanupExpiredMedia(database, deleteStoredMediaObject, new Date(), deleteStoredMediaPrefix).catch(error => {
  process.stderr.write(JSON.stringify({ event: 'media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
});


const storyCleanupTimer = setInterval(() => {
  void cleanupExpiredStories(database).then(count => {
    if (count > 0) process.stdout.write(JSON.stringify({ event: 'expired_stories_cleaned', count }) + '\\n');
  }).catch(error => {
    process.stderr.write(JSON.stringify({ event: 'story_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
  });
}, 60 * 60 * 1000);
storyCleanupTimer.unref();
void cleanupExpiredStories(database).catch(error => {
  process.stderr.write(JSON.stringify({ event: 'story_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
});


const storyMediaCleanupTimer = setInterval(() => {
  void cleanupOrphanedStoryMedia(database, deleteStoredMediaObject).then(count => {
    if (count > 0) process.stdout.write(JSON.stringify({ event: 'orphaned_story_media_cleaned', count }) + '\\n');
  }).catch(error => {
    process.stderr.write(JSON.stringify({ event: 'story_media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
  });
}, 60 * 60 * 1000);
storyMediaCleanupTimer.unref();
void cleanupOrphanedStoryMedia(database, deleteStoredMediaObject).catch(error => {
  process.stderr.write(JSON.stringify({ event: 'story_media_cleanup_error', error: error instanceof Error ? error.message.slice(0, 300) : 'Unknown cleanup error' }) + '\\n');
});
