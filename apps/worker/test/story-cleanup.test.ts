import test from 'node:test';
import assert from 'node:assert/strict';
import { cleanupExpiredStories } from '../src/story-cleanup.js';

const now = new Date('2026-12-01T12:00:00.000Z');

function database(candidateIds: string[]) {
  const calls: Array<{ sql: string; values?: unknown[] }> = [];
  const client = {
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      if (sql.includes('pg_try_advisory_lock')) return { rows: [{ locked: true }], rowCount: 1 };
      if (sql.includes('DELETE FROM stories')) return { rows: [], rowCount: 1 };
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

test('deletes expired Story rows under an advisory lock', async () => {
  const { pool, calls } = database(['story-1', 'story-2']);
  const count = await cleanupExpiredStories(pool, now);
  assert.equal(count, 2);
  assert.equal(calls.filter(call => call.sql.includes('DELETE FROM stories')).length, 2);
  assert.ok(calls.every(call => !call.sql.includes('media_assets')));
});

test('does not delete a Story when another worker owns its lock', async () => {
  const { pool, calls } = database(['story-1']);
  pool.connect = async () => ({
    async query(sql: string, values?: unknown[]) {
      calls.push({ sql, values });
      if (sql.includes('pg_try_advisory_lock')) return { rows: [{ locked: false }], rowCount: 1 };
      return { rows: [], rowCount: 0 };
    },
    release() {},
  });
  assert.equal(await cleanupExpiredStories(pool, now), 0);
  assert.equal(calls.some(call => call.sql.includes('DELETE FROM stories')), false);
});

test('does not connect when no expired Stories exist', async () => {
  const pool = {
    async query() { return { rows: [], rowCount: 0 }; },
    async connect() { throw new Error('should not connect'); },
  } as any;
  assert.equal(await cleanupExpiredStories(pool, now), 0);
});
