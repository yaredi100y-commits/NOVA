import test from 'node:test';
import assert from 'node:assert/strict';
import { cleanupOrphanedStoryMedia } from '../src/story-media-cleanup.js';

const now = new Date('2026-12-01T12:00:00.000Z');
const cutoff = new Date(now.getTime() - 14 * 24 * 60 * 60 * 1000);
const asset = {
  id: 'asset-1',
  object_key: 'users/u1/content/original.mp4',
  processed_object_key: 'users/u1/content/processed.mp4',
  thumbnail_object_key: 'users/u1/content/thumbnail.jpg',
  hls_object_prefix: 'processed/u1/asset-1/hls/',
};

function database(candidateIds: string[], currentAsset: typeof asset | null, updateCount = 1) {
  const calls: Array<{ sql: string; values?: unknown[] }> = [];
  const client = {
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      if (sql.includes('pg_try_advisory_lock')) return { rows: [{ locked: true }], rowCount: 1 };
      if (sql.includes('SELECT ma.id, ma.object_key')) return { rows: currentAsset ? [currentAsset] : [], rowCount: currentAsset ? 1 : 0 };
      if (sql.includes("SET status = 'DELETED'")) return { rows: [], rowCount: updateCount };
      return { rows: [], rowCount: 1 };
    },
    release() {},
  };
  const pool = {
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      return { rows: candidateIds.map(id => ({ id })), rowCount: candidateIds.length };
    },
    async connect() { return client; },
  } as any;
  return { pool, calls };
}

test('deletes all original and processed objects for an old unreferenced asset', async () => {
  const { pool, calls } = database(['asset-1'], asset);
  const deleted: string[] = [];
  const prefixes: string[] = [];
  const count = await cleanupOrphanedStoryMedia(pool, async key => { deleted.push(key); }, now, async prefix => { prefixes.push(prefix); });
  assert.equal(count, 1);
  assert.deepEqual(deleted, [asset.object_key, asset.processed_object_key, asset.thumbnail_object_key]);
  assert.deepEqual(prefixes, [asset.hls_object_prefix]);
  assert.deepEqual(calls[0].values, [cutoff, 50]);
  const recheck = calls.find(call => call.sql.includes('SELECT ma.id, ma.object_key'));
  assert.ok(recheck?.sql.includes('message_attachments'));
  assert.ok(recheck?.sql.includes('content_items'));
  assert.ok(recheck?.sql.includes('profiles'));
  assert.ok(recheck?.sql.includes('stories'));
});

test('does not delete anything if the asset gained a reference before recheck', async () => {
  const { pool } = database(['asset-1'], null);
  const deleted: string[] = [];
  assert.equal(await cleanupOrphanedStoryMedia(pool, async key => { deleted.push(key); }, now), 0);
  assert.deepEqual(deleted, []);
});

test('does not mark an asset deleted if storage deletion fails', async () => {
  const { pool, calls } = database(['asset-1'], asset);
  await assert.rejects(
    cleanupOrphanedStoryMedia(pool, async () => { throw new Error('storage unavailable'); }, now),
    /storage unavailable/,
  );
  assert.equal(calls.some(call => call.sql.includes("SET status = 'DELETED'")), false);
});

test('does not touch assets if another worker owns the advisory lock', async () => {
  const { pool, calls } = database(['asset-1'], asset);
  pool.connect = async () => ({
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      if (sql.includes('pg_try_advisory_lock')) return { rows: [{ locked: false }], rowCount: 1 };
      return { rows: [], rowCount: 0 };
    },
    release() {},
  });
  const deleted: string[] = [];
  assert.equal(await cleanupOrphanedStoryMedia(pool, async key => { deleted.push(key); }, now), 0);
  assert.deepEqual(deleted, []);
});

test('does not connect when there are no old unreferenced candidates', async () => {
  const pool = {
    async query() { return { rows: [], rowCount: 0 }; },
    async connect() { throw new Error('should not connect'); },
  } as any;
  assert.equal(await cleanupOrphanedStoryMedia(pool, async () => {}, now), 0);
});
