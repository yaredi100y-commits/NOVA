import test from 'node:test';
import assert from 'node:assert/strict';
import { cleanupExpiredMedia } from '../src/media-cleanup.js';

const now = new Date('2026-11-28T12:00:00.000Z');
const cutoff = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);

function database(asset: any) {
  const calls: Array<{ sql: string; values?: unknown[] }> = [];
  const client = {
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      if (sql.includes('pg_try_advisory_lock')) return { rows: [{ locked: true }], rowCount: 1 };
      if (sql.includes('SELECT id, status, object_key')) return { rows: asset ? [asset] : [], rowCount: asset ? 1 : 0 };
      if (sql.includes("SET status = 'DELETED'")) return { rows: [], rowCount: 1 };
      return { rows: [], rowCount: 1 };
    },
    release() {},
  };
  const pool = {
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      return { rows: [{ id: 'asset-1' }], rowCount: 1 };
    },
    async connect() { return client; },
  } as any;
  return { pool, calls };
}

test('deletes expired rejected asset objects before marking the row DELETED', async () => {
  const asset = {
    id: 'asset-1', status: 'REJECTED', object_key: 'uploads/u1/a1',
    processed_object_key: 'processed/u1/a1/media.webp',
    thumbnail_object_key: 'processed/u1/a1/thumbnail.webp',
    hls_playlist_object_key: 'processed/u1/a1/hls/index.m3u8',
    hls_encryption_key_object_key: 'processed/u1/a1/hls/encryption.key',
    hls_object_prefix: 'processed/u1/a1/hls/',
  };
  const { pool, calls } = database(asset);
  const deleted: string[] = [];
  const prefixes: string[] = [];
  const count = await cleanupExpiredMedia(pool, async key => { deleted.push(key); }, now, async prefix => { prefixes.push(prefix); });
  assert.equal(count, 1);
  assert.deepEqual(deleted, [asset.object_key, asset.processed_object_key, asset.thumbnail_object_key, asset.hls_playlist_object_key, asset.hls_encryption_key_object_key]);
  assert.deepEqual(prefixes, [asset.hls_object_prefix]);
  assert.ok(calls.findIndex(call => call.sql.includes("SET status = 'DELETED'")) > 0);
  assert.ok(calls[0].sql.includes("status IN ('PENDING', 'REJECTED')"));
  assert.deepEqual(calls[0].values, [cutoff, 100]);
});

test('does not update the database when object deletion fails', async () => {
  const { pool, calls } = database({
    id: 'asset-1', status: 'PENDING', object_key: 'uploads/u1/a1',
    processed_object_key: null, thumbnail_object_key: null,
    hls_playlist_object_key: null, hls_encryption_key_object_key: null, hls_object_prefix: null,
  });
  await assert.rejects(
    cleanupExpiredMedia(pool, async () => { throw new Error('storage unavailable'); }, now),
    /storage unavailable/,
  );
  assert.equal(calls.some(call => call.sql.includes("SET status = 'DELETED'")), false);
});

test('does not touch assets when another worker owns the advisory lock', async () => {
  const { pool, calls } = database(null);
  const originalConnect = pool.connect;
  pool.connect = async () => ({
    async query(sql: string) {
      calls.push({ sql });
      return { rows: [{ locked: false }], rowCount: 1 };
    },
    release() {},
  });
  const deleted: string[] = [];
  const count = await cleanupExpiredMedia(pool, async key => { deleted.push(key); }, now);
  assert.equal(count, 0);
  assert.deepEqual(deleted, []);
  pool.connect = originalConnect;
});

test('does not query or delete when there are no expired candidates', async () => {
  const pool = {
    async query() { return { rows: [], rowCount: 0 }; },
    async connect() { throw new Error('should not connect'); },
  } as any;
  assert.equal(await cleanupExpiredMedia(pool, async () => {}, now), 0);
});


test('deletes every object under the HLS prefix, including unindexed segments, before marking DELETED', async () => {
  const asset = {
    id: 'asset-hls', status: 'REJECTED', object_key: 'uploads/u1/hls',
    processed_object_key: 'processed/u1/asset-hls/media.mp4',
    thumbnail_object_key: 'processed/u1/asset-hls/thumbnail.jpg',
    hls_playlist_object_key: 'processed/u1/asset-hls/hls/index.m3u8',
    hls_encryption_key_object_key: 'processed/u1/asset-hls/hls/encryption.key',
    hls_object_prefix: 'processed/u1/asset-hls/hls/',
  };
  const { pool, calls } = database(asset);
  const deletedObjects: string[] = [];
  const deletedPrefixes: string[] = [];

  const count = await cleanupExpiredMedia(
    pool,
    async key => { deletedObjects.push(key); },
    now,
    async prefix => { deletedPrefixes.push(prefix); },
  );

  assert.equal(count, 1);
  assert.deepEqual(deletedPrefixes, ['processed/u1/asset-hls/hls/']);
  assert.ok(deletedObjects.includes(asset.hls_playlist_object_key));
  assert.ok(deletedObjects.includes(asset.hls_encryption_key_object_key));
  assert.ok(calls.findIndex(call => call.sql.includes("SET status = 'DELETED'")) > 0);
});

test('keeps the asset row eligible for retry when HLS prefix deletion is unavailable', async () => {
  const { pool, calls } = database({
    id: 'asset-hls', status: 'REJECTED', object_key: 'uploads/u1/hls',
    processed_object_key: null, thumbnail_object_key: null,
    hls_playlist_object_key: 'processed/u1/asset-hls/hls/index.m3u8',
    hls_encryption_key_object_key: 'processed/u1/asset-hls/hls/encryption.key',
    hls_object_prefix: 'processed/u1/asset-hls/hls/',
  });

  await assert.rejects(
    cleanupExpiredMedia(pool, async () => {}, now),
    /HLS prefix cleanup is not configured/,
  );
  assert.equal(calls.some(call => call.sql.includes("SET status = 'DELETED'")), false);
});

test('keeps the asset row eligible for retry when bulk HLS prefix deletion fails', async () => {
  const { pool, calls } = database({
    id: 'asset-hls', status: 'REJECTED', object_key: 'uploads/u1/hls',
    processed_object_key: null, thumbnail_object_key: null,
    hls_playlist_object_key: 'processed/u1/asset-hls/hls/index.m3u8',
    hls_encryption_key_object_key: 'processed/u1/asset-hls/hls/encryption.key',
    hls_object_prefix: 'processed/u1/asset-hls/hls/',
  });

  await assert.rejects(
    cleanupExpiredMedia(
      pool,
      async () => {},
      now,
      async () => { throw new Error('bulk HLS deletion failed'); },
    ),
    /bulk HLS deletion failed/,
  );
  assert.equal(calls.some(call => call.sql.includes("SET status = 'DELETED'")), false);
});
