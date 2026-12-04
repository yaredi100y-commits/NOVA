import test from 'node:test';
import assert from 'node:assert/strict';
import type { Pool } from 'pg';
import { MediaProcessor } from '../src/media-processor.js';

process.env.S3_BUCKET = 'winna-test';
process.env.S3_ACCESS_KEY_ID = 'test-access-key';
process.env.S3_SECRET_ACCESS_KEY = 'test-secret-key';

function createDatabase(lockAcquired: boolean) {
  const calls: string[] = [];
  let released = false;
  const client = {
    async query(sql: string) {
      calls.push(sql);
      if (sql.includes('pg_try_advisory_lock')) {
        return { rows: [{ locked: lockAcquired }] };
      }
      return { rows: [{ pg_advisory_unlock: true }] };
    },
    release() { released = true; },
  };
  const database = {
    async connect() { return client; },
    async query() { return { rows: [] }; },
  };
  return { database: database as unknown as Pool, calls, wasReleased: () => released };
}

test('does not process an asset when another worker owns its advisory lock', async () => {
  const fake = createDatabase(false);
  const processor = new MediaProcessor(fake.database);

  await assert.rejects(
    processor.process('asset-locked'),
    /already being processed by another worker/,
  );

  assert.equal(fake.calls.length, 1);
  assert.match(fake.calls[0], /pg_try_advisory_lock/);
  assert.equal(fake.wasReleased(), true);
});

test('releases the advisory lock and database connection after processing fails', async () => {
  const fake = createDatabase(true);
  const processor = new MediaProcessor(fake.database);

  await assert.rejects(processor.process('missing-asset'), /Media asset does not exist/);

  assert.equal(fake.calls.length, 2);
  assert.match(fake.calls[0], /pg_try_advisory_lock/);
  assert.match(fake.calls[1], /pg_advisory_unlock/);
  assert.equal(fake.wasReleased(), true);
});
