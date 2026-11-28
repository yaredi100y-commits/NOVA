import net from 'node:net';
import { createReadStream } from 'node:fs';

function drain(socket: net.Socket): Promise<void> {
  return new Promise((resolve, reject) => {
    socket.once('drain', resolve);
    socket.once('error', reject);
  });
}

export async function scanWithClamAv(path: string): Promise<void> {
  const socket = net.createConnection({
    host: process.env.CLAMAV_HOST ?? '127.0.0.1',
    port: Number(process.env.CLAMAV_PORT ?? 3310),
  });
  socket.setTimeout(Number(process.env.CLAMAV_TIMEOUT_MS ?? 600000));
  await new Promise<void>((resolve, reject) => {
    socket.once('connect', resolve);
    socket.once('error', reject);
    socket.once('timeout', () => reject(new Error('ClamAV connection timed out')));
  });

  try {
    socket.write(Buffer.from('zINSTREAM\\0'));
    for await (const raw of createReadStream(path)) {
      const chunk = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
      const size = Buffer.alloc(4);
      size.writeUInt32BE(chunk.length, 0);
      if (!socket.write(size)) await drain(socket);
      if (!socket.write(chunk)) await drain(socket);
    }
    socket.write(Buffer.alloc(4));
    const response = await new Promise<string>((resolve, reject) => {
      let result = '';
      socket.on('data', (data: Buffer) => {
        result += data.toString('utf8');
        if (result.includes('\\0')) resolve(result.replace(/\\0/g, '').trim());
      });
      socket.once('error', reject);
      socket.once('timeout', () => reject(new Error('ClamAV scan timed out')));
    });
    if (response.includes('FOUND')) throw new Error('MALWARE_DETECTED');
    if (!response.endsWith('OK')) throw new Error('ClamAV did not return a clean scan result');
  } finally {
    socket.destroy();
  }
}
