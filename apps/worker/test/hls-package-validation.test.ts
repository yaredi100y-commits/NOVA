import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { validateHlsPackage } from '../src/media-processor.js';

async function withPackage(
  playlist = '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-KEY:METHOD=AES-128,URI="encryption.key"\n#EXTINF:6.0,\nsegment_00000.ts\n#EXT-X-ENDLIST\n',
  key = Buffer.alloc(16, 7),
  segment = Buffer.from('test-segment'),
  run: (dir: string) => Promise<void>,
) {
  const dir = await mkdtemp(join(tmpdir(), 'nova-hls-test-'));
  try {
    await writeFile(join(dir, 'index.m3u8'), playlist);
    if (key) await writeFile(join(dir, 'encryption.key'), key);
    if (segment) await writeFile(join(dir, 'segment_00000.ts'), segment);
    await run(dir);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
}

test('accepts a complete AES-128 HLS VOD package', async () => {
  await withPackage(undefined, undefined, undefined, async (dir) => {
    await validateHlsPackage(dir);
  });
});

test('rejects a playlist that does not declare AES-128 encryption', async () => {
  const playlist = '#EXTM3U\n#EXTINF:6.0,\nsegment_00000.ts\n#EXT-X-ENDLIST\n';
  await withPackage(playlist, undefined, undefined, async (dir) => {
    await assert.rejects(validateHlsPackage(dir), /expected AES-128 key/);
  });
});

test('rejects an AES key that is not exactly 16 bytes', async () => {
  await withPackage(undefined, Buffer.alloc(15), undefined, async (dir) => {
    await assert.rejects(validateHlsPackage(dir), /exactly 16 bytes/);
  });
});

test('rejects a playlist with a missing segment', async () => {
  const playlist = '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="encryption.key"\n#EXTINF:6.0,\nsegment_00001.ts\n#EXT-X-ENDLIST\n';
  await withPackage(playlist, undefined, undefined, async (dir) => {
    await assert.rejects(validateHlsPackage(dir), /missing segment/);
  });
});

test('rejects unsafe segment paths', async () => {
  const playlist = '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="encryption.key"\n#EXTINF:6.0,\n../outside.ts\n#EXT-X-ENDLIST\n';
  await withPackage(playlist, undefined, undefined, async (dir) => {
    await assert.rejects(validateHlsPackage(dir), /unsafe segment references/);
  });
});

test('rejects a playlist without the VOD end marker', async () => {
  const playlist = '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="encryption.key"\n#EXTINF:6.0,\nsegment_00000.ts\n';
  await withPackage(playlist, undefined, undefined, async (dir) => {
    await assert.rejects(validateHlsPackage(dir), /incomplete/);
  });
});
