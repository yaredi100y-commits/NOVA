import assert from 'node:assert/strict';
import { createServer, type Server } from 'node:net';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, it } from 'node:test';
import { scanWithClamAv } from '../src/clamav-scanner.js';

const servers: Server[] = [];
const directories: string[] = [];
const originalHost = process.env.CLAMAV_HOST;
const originalPort = process.env.CLAMAV_PORT;
const originalTimeout = process.env.CLAMAV_TIMEOUT_MS;

async function runFakeClamAv(reply: string, payload = 'WINNA test media') {
  const server = createServer((socket) => {
    let received = Buffer.alloc(0);
    socket.on('data', (chunk) => {
      received = Buffer.concat([received, chunk]);
      if (
        received.length >= 18 &&
        received.subarray(-4).equals(Buffer.alloc(4))
      ) {
        socket.end(reply + '\0');
      }
    });
  });
  servers.push(server);
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address();
  assert.ok(address && typeof address !== 'string');

  const directory = await mkdtemp(join(tmpdir(), 'winna-clamav-test-'));
  directories.push(directory);
  const file = join(directory, 'sample.bin');
  await writeFile(file, payload);
  process.env.CLAMAV_HOST = '127.0.0.1';
  process.env.CLAMAV_PORT = String(address.port);
  process.env.CLAMAV_TIMEOUT_MS = '2000';
  await scanWithClamAv(file);
}

afterEach(async () => {
  await Promise.all(servers.splice(0).map((server) =>
    new Promise<void>((resolve) => server.close(() => resolve())),
  ));
  await Promise.all(directories.splice(0).map((directory) =>
    rm(directory, { recursive: true, force: true }),
  ));
  if (originalHost === undefined) delete process.env.CLAMAV_HOST;
  else process.env.CLAMAV_HOST = originalHost;
  if (originalPort === undefined) delete process.env.CLAMAV_PORT;
  else process.env.CLAMAV_PORT = originalPort;
  if (originalTimeout === undefined) delete process.env.CLAMAV_TIMEOUT_MS;
  else process.env.CLAMAV_TIMEOUT_MS = originalTimeout;
});

describe('ClamAV scanner protocol', () => {
  it('accepts an explicit clean verdict', async () => {
    await runFakeClamAv('stream: OK');
  });

  it('rejects a malware verdict', async () => {
    await assert.rejects(
      runFakeClamAv('stream: Eicar-Test-Signature FOUND'),
      /MALWARE_DETECTED/,
    );
  });

  it('fails closed when the scanner returns an unknown verdict', async () => {
    await assert.rejects(
      runFakeClamAv('stream: ERROR'),
      /did not return a clean scan result/,
    );
  });
});
