import test from 'node:test';
import assert from 'node:assert/strict';
import type { Pool } from 'pg';
import type { Queue } from 'bullmq';
import { recoverStalledMedia } from '../src/media-recovery.js';

test('re-enqueues uploaded and stale processing assets with bounded deterministic IDs', async () => {
  const sqlCalls: Array<{ sql: string; values: unknown[] }> = [];
  const jobs: Array<{ name: string; data: unknown; options: Record<string, unknown> }> = [];
  const database = {
    async query(sql: string, values: unknown[]) {
      sqlCalls.push({ sql, values });
      return { rows: [{ id: 'asset-uploaded' }, { id: 'asset-stalled' }] };
    },
  } as unknown as Pool;
  const queue = {
    async add(name: string, data: unknown, options: Record<string, unknown>) {
      jobs.push({ name, data, options });
      return { id: options.jobId };
    },
  } as unknown as Queue;
  const now = new Date('2026-11-28T12:30:00.000Z');

  const count = await recoverStalledMedia(database, queue, now);

  assert.equal(count, 2);
  assert.match(sqlCalls[0].sql, /status = 'UPLOADED'/);
  assert.match(sqlCalls[0].sql, /status = 'PROCESSING' AND updated_at <= \$2/);
  assert.equal(sqlCalls[0].values[0], now);
  assert.equal((sqlCalls[0].values[1] as Date).toISOString(), '2026-11-28T11:45:00.000Z');
  assert.equal(jobs.length, 2);
  assert.equal(jobs[0].name, 'process-media');
  assert.deepEqual(jobs[0].data, { assetId: 'asset-uploaded' });
  assert.equal(jobs[0].options.jobId, 'recovery-asset-uploaded-495270');
  assert.equal(jobs[0].options.attempts, 8);
});

test('does not enqueue when no media assets require recovery', async () => {
  const database = {
    async query() { return { rows: [] }; },
  } as unknown as Pool;
  let addCalls = 0;
  const queue = {
    async add() { addCalls += 1; return { id: 'unused' }; },
  } as unknown as Queue;

  const count = await recoverStalledMedia(database, queue, new Date('2026-11-28T12:30:00.000Z'));

  assert.equal(count, 0);
  assert.equal(addCalls, 0);
});
