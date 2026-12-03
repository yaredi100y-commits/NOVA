import { DeleteObjectCommand, GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { Pool } from 'pg';
import { fileTypeFromFile } from 'file-type';
import sharp from 'sharp';
import { createReadStream, createWriteStream, promises as fs } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { spawn } from 'node:child_process';
import { scanWithClamAv } from './clamav-scanner.js';

type Asset = {
  [column: string]: any;
  id: string; owner_id: string; purpose: string; status: string;
  object_key: string; mime_type: string; size_bytes: string; expires_at: Date;
  trim_start_seconds: number | null; trim_end_seconds: number | null;
  cover_at_seconds: number | null;
};
type StatusRow = { [column: string]: any; status: string };
type Probe = {
  format?: { duration?: string };
  streams?: Array<{ codec_type?: string; width?: number; height?: number }>;
};
class PermanentMediaError extends Error {}

/** Validate the complete encrypted HLS VOD package before uploading any objects. */
export async function validateHlsPackage(hlsDir: string): Promise<void> {
  const playlistPath = join(hlsDir, 'index.m3u8');
  const keyPath = join(hlsDir, 'encryption.key');
  let playlist: string;
  try {
    playlist = await fs.readFile(playlistPath, 'utf8');
  } catch {
    throw new PermanentMediaError('HLS playlist is missing or unreadable');
  }
  if (!playlist.startsWith('#EXTM3U') || !playlist.includes('#EXT-X-ENDLIST')) {
    throw new PermanentMediaError('HLS VOD playlist is incomplete');
  }
  if (!/^#EXT-X-KEY:METHOD=AES-128,URI="encryption\\.key"(?:,|$)/m.test(playlist)) {
    throw new PermanentMediaError('HLS playlist does not reference the expected AES-128 key');
  }
  let key: Buffer;
  try {
    key = await fs.readFile(keyPath);
  } catch {
    throw new PermanentMediaError('HLS encryption key is missing or unreadable');
  }
  if (key.length !== 16) {
    throw new PermanentMediaError('HLS AES-128 key must contain exactly 16 bytes');
  }

  const segments = playlist.split(/\\r?\\n/)
    .map((line) => line.trim())
    .filter((line) => line.length > 0 && !line.startsWith('#'));
  if (segments.length === 0 || segments.some((name) => !/^segment_\\d{5}\\.ts$/.test(name))) {
    throw new PermanentMediaError('HLS playlist contains missing or unsafe segment references');
  }
  for (const name of segments) {
    let stats;
    try {
      stats = await fs.stat(join(hlsDir, name));
    } catch {
      throw new PermanentMediaError('HLS playlist references a missing segment');
    }
    if (!stats.isFile() || stats.size === 0) {
      throw new PermanentMediaError('HLS playlist references an empty or invalid segment');
    }
  }
}

const signatures: Record<string, string[]> = {
  'image/jpeg': ['image/jpeg'], 'image/png': ['image/png'], 'image/webp': ['image/webp'],
  'video/mp4': ['video/mp4'], 'video/webm': ['video/webm'],
  'audio/mpeg': ['audio/mpeg'], 'audio/mp4': ['audio/mp4', 'video/mp4'],
  'audio/ogg': ['audio/ogg'], 'audio/wav': ['audio/wav', 'audio/x-wav'],
  'application/pdf': ['application/pdf'],
};

function run(command: string, args: string[], timeout = 1800000): Promise<void> {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: ['ignore', 'ignore', 'pipe'] });
    let stderr = '';
    const timer = setTimeout(() => child.kill('SIGKILL'), timeout);
    child.stderr.on('data', (chunk: Buffer) => { stderr = (stderr + chunk.toString()).slice(-3000); });
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('close', code => {
      clearTimeout(timer);
      if (code === 0) resolve();
      else reject(new PermanentMediaError(command + ' failed: ' + stderr.slice(-400)));
    });
  });
}

async function probe(path: string): Promise<Probe> {
  return new Promise((resolve, reject) => {
    const child = spawn('ffprobe', [
      '-v', 'error', '-show_entries', 'format=duration:stream=codec_type,width,height',
      '-of', 'json', path,
    ], { stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = ''; let stderr = '';
    const timer = setTimeout(() => child.kill('SIGKILL'), 60000);
    child.stdout.on('data', (chunk: Buffer) => { stdout += chunk.toString(); });
    child.stderr.on('data', (chunk: Buffer) => { stderr += chunk.toString(); });
    child.once('error', error => { clearTimeout(timer); reject(error); });
    child.once('close', code => {
      clearTimeout(timer);
      if (code !== 0) return reject(new PermanentMediaError('Media probe failed: ' + stderr.slice(-400)));
      try { resolve(JSON.parse(stdout) as Probe); }
      catch { reject(new PermanentMediaError('Media metadata could not be read')); }
    });
  });
}

export class MediaProcessor {
  private readonly bucket = process.env.S3_BUCKET ?? '';
  private readonly s3: S3Client;

  constructor(private readonly db: Pool) {
    const accessKeyId = process.env.S3_ACCESS_KEY_ID ?? '';
    const secretAccessKey = process.env.S3_SECRET_ACCESS_KEY ?? '';
    if (!this.bucket || !accessKeyId || !secretAccessKey) {
      throw new Error('S3-compatible storage configuration is incomplete');
    }
    this.s3 = new S3Client({
      region: process.env.S3_REGION ?? 'auto',
      endpoint: process.env.S3_ENDPOINT || undefined,
      forcePathStyle: process.env.S3_FORCE_PATH_STYLE !== 'false',
      credentials: { accessKeyId, secretAccessKey },
    });
  }

  async process(assetId: string) {
    // A session-level advisory lock prevents duplicate workers from processing
    // the same asset concurrently. PostgreSQL releases it automatically if the
    // worker process or its database connection dies, allowing BullMQ retries.
    const lockClient = await this.db.connect();
    let acquired = false;
    try {
      const lock = await lockClient.query<{ locked: boolean }>(
        'SELECT pg_try_advisory_lock(hashtextextended($1, 0)) AS locked',
        [assetId],
      );
      acquired = lock.rows[0]?.locked === true;
      if (!acquired) {
        throw new Error('Media asset is already being processed by another worker');
      }
      return await this.processWithLock(assetId);
    } finally {
      try {
        if (acquired) {
          await lockClient.query(
            'SELECT pg_advisory_unlock(hashtextextended($1, 0))',
            [assetId],
          );
        }
      } finally {
        lockClient.release();
      }
    }
  }

  private async processWithLock(assetId: string) {
    const found = await this.db.query<Asset>(
      'SELECT id, owner_id, purpose, status, object_key, mime_type, size_bytes::text, expires_at, trim_start_seconds, trim_end_seconds, cover_at_seconds FROM media_assets WHERE id = $1',
      [assetId],
    );
    const asset = found.rows[0];
    if (!asset) throw new PermanentMediaError('Media asset does not exist');
    if (asset.status === 'READY') return { assetId, status: 'READY' };
    if (asset.status === 'REJECTED' || asset.status === 'DELETED') return { assetId, status: asset.status };
    if (!['UPLOADED', 'PROCESSING'].includes(asset.status)) throw new Error('Media asset is not queued');
    if (new Date(asset.expires_at).getTime() > Date.now()) {
      throw new Error('Signed upload URL has not expired yet');
    }

    const claimed = await this.db.query<Asset>(
      "UPDATE media_assets SET status = 'PROCESSING', processing_error = NULL WHERE id = $1 AND status IN ('UPLOADED', 'PROCESSING') RETURNING id, owner_id, purpose, status, object_key, mime_type, size_bytes::text, expires_at, trim_start_seconds, trim_end_seconds, cover_at_seconds",
      [assetId],
    );
    if (!claimed.rows[0]) {
      const current = await this.db.query<StatusRow>('SELECT status FROM media_assets WHERE id = $1', [assetId]);
      if (current.rows[0]?.status === 'READY') return { assetId, status: 'READY' };
      throw new Error('Media processing claim was not acquired');
    }

    const dir = await fs.mkdtemp(join(tmpdir(), 'nova-media-'));
    const source = join(dir, 'source');
    const generatedOutputKeys: string[] = [];
    try {
      const object = await this.s3.send(new GetObjectCommand({ Bucket: this.bucket, Key: asset.object_key }));
      if (!object.Body) throw new Error('Source object is empty');
      await pipeline(object.Body as Readable, createWriteStream(source));
      const stats = await fs.stat(source);
      if (stats.size !== Number(asset.size_bytes)) throw new PermanentMediaError('Uploaded file size mismatch');

      const detected = await fileTypeFromFile(source);
      if (!detected || !(signatures[asset.mime_type] ?? []).includes(detected.mime)) {
        throw new PermanentMediaError('File signature does not match declared type');
      }
      await scanWithClamAv(source);

      let output: string; let outputMime: string; let thumbnail: string | null = null;
      let width: number | null = null; let height: number | null = null; let duration: number | null = null;
      let hlsPlaylistObjectKey: string | null = null;
      let hlsEncryptionKeyObjectKey: string | null = null;
      let hlsObjectPrefix: string | null = null;

      if (asset.mime_type === 'application/pdf') {
        // PDF documents are signature-checked and scanned by ClamAV above, then stored privately unchanged.
        output = source;
        outputMime = 'application/pdf';
      } else if (asset.mime_type.startsWith('image/')) {
        const limit = Number(process.env.MEDIA_MAX_DIMENSION ?? 8192);
        try {
          const meta = await sharp(source, { failOn: 'error', limitInputPixels: 80000000 }).rotate().metadata();
          if (!meta.width || !meta.height || meta.width > limit || meta.height > limit) {
            throw new PermanentMediaError('Image dimensions exceed limits');
          }
          width = meta.width; height = meta.height;
          output = join(dir, 'media.webp'); thumbnail = join(dir, 'thumbnail.webp');
          await sharp(source, { failOn: 'error', limitInputPixels: 80000000 }).rotate()
            .resize({ width: 2560, height: 2560, fit: 'inside', withoutEnlargement: true })
            .webp({ quality: 82 }).toFile(output);
          await sharp(source, { failOn: 'error', limitInputPixels: 80000000 }).rotate()
            .resize({ width: 640, height: 640, fit: 'inside', withoutEnlargement: true })
            .webp({ quality: 78 }).toFile(thumbnail);
          outputMime = 'image/webp';
        } catch (error) {
          if (error instanceof PermanentMediaError) throw error;
          throw new PermanentMediaError('Image could not be decoded safely');
        }
      } else {
        const info = await probe(source);
        const seconds = Number(info.format?.duration ?? 0);
        if (!Number.isFinite(seconds) || seconds <= 0) throw new PermanentMediaError('Invalid media duration');
        const video = asset.mime_type.startsWith('video/');
        const max = Number(process.env[video ? 'MEDIA_MAX_VIDEO_DURATION_SECONDS' : 'MEDIA_MAX_AUDIO_DURATION_SECONDS'] ?? (video ? 3600 : 14400));
        const trimStart = asset.trim_start_seconds;
        const trimEnd = asset.trim_end_seconds;
        const requestedCoverAt = asset.cover_at_seconds;
        if ((trimStart === null) !== (trimEnd === null) || (trimStart !== null && !video)) {
          throw new PermanentMediaError('Invalid media trim settings');
        }
        if (trimStart !== null && trimEnd !== null &&
            (trimStart < 0 || trimEnd <= trimStart || trimEnd - trimStart < 1 || trimEnd > seconds + 0.05)) {
          throw new PermanentMediaError('Video trim range is outside the source duration');
        }
        if (requestedCoverAt !== null && (!video || requestedCoverAt < 0 || requestedCoverAt > seconds)) {
          throw new PermanentMediaError('Video cover position is outside the source duration');
        }
        if (seconds > max) throw new PermanentMediaError('Media duration exceeds limits');
        duration = Math.ceil(seconds);
        const stream = info.streams?.find(item => item.codec_type === 'video');
        if (video) {
          const dimensionLimit = Number(process.env.MEDIA_MAX_DIMENSION ?? 8192);
          if (!stream?.width || !stream.height || stream.width > dimensionLimit || stream.height > dimensionLimit) {
            throw new PermanentMediaError('Video dimensions exceed limits');
          }
          width = stream.width; height = stream.height;
          output = join(dir, 'media.mp4'); thumbnail = join(dir, 'thumbnail.jpg');
          const effectiveStart = trimStart ?? 0;
          const effectiveDuration = trimEnd !== null ? trimEnd - effectiveStart : seconds;
          duration = Math.ceil(effectiveDuration);
          await run('ffmpeg', [
            '-y', '-i', source,
            '-ss', String(effectiveStart), '-t', String(effectiveDuration),
            '-map', '0:v:0', '-map', '0:a?', '-sn', '-dn', '-map_metadata', '-1', '-c:v', 'libx264', '-preset', 'veryfast',
            '-crf', '24', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '128k',
            '-movflags', '+faststart', '-f', 'mp4', output,
          ]);

          // Produce an encrypted HLS VOD rendition alongside the MP4 fallback.
          const hlsDir = join(dir, 'hls');
          await fs.mkdir(hlsDir, { recursive: true });
          const hlsKeyPath = join(hlsDir, 'encryption.key');
          const hlsKeyInfoPath = join(dir, 'hls-key-info.txt');
          await fs.writeFile(hlsKeyPath, randomBytes(16), { mode: 0o600 });
          await fs.writeFile(hlsKeyInfoPath, `encryption.key\n${hlsKeyPath}\n`, { mode: 0o600 });
          await run('ffmpeg', [
            '-y', '-i', source,
            '-ss', String(effectiveStart), '-t', String(effectiveDuration),
            '-map', '0:v:0', '-map', '0:a?', '-sn', '-dn', '-map_metadata', '-1',
            '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '24', '-pix_fmt', 'yuv420p',
            '-c:a', 'aac', '-b:a', '128k',
            '-hls_time', '6', '-hls_playlist_type', 'vod', '-hls_flags', 'independent_segments',
            '-hls_key_info_file', hlsKeyInfoPath,
            '-hls_segment_filename', join(hlsDir, 'segment_%05d.ts'),
            '-f', 'hls', join(hlsDir, 'index.m3u8'),
          ]);
          await validateHlsPackage(hlsDir);
          const hlsPrefix = `processed/${asset.owner_id}/${asset.id}/hls`;
          hlsObjectPrefix = `${hlsPrefix}/`;
          hlsEncryptionKeyObjectKey = `${hlsPrefix}/encryption.key`;
          for (const filename of (await fs.readdir(hlsDir)).sort()) {
            const localPath = join(hlsDir, filename);
            const fileStats = await fs.stat(localPath);
            if (!fileStats.isFile()) continue;
            const objectKey = `${hlsPrefix}/${filename}`;
            const contentType = filename.endsWith('.m3u8')
              ? 'application/vnd.apple.mpegurl'
              : filename.endsWith('.ts') ? 'video/mp2t' : 'application/octet-stream';
            await this.s3.send(new PutObjectCommand({
              Bucket: this.bucket, Key: objectKey, Body: createReadStream(localPath),
              ContentLength: fileStats.size, ContentType: contentType,
              Metadata: { 'asset-id': asset.id, 'owner-id': asset.owner_id },
            }));
            generatedOutputKeys.push(objectKey);
          }
          hlsPlaylistObjectKey = `${hlsPrefix}/index.m3u8`;

          const coverPosition = requestedCoverAt ?? (effectiveStart + Math.min(1, effectiveDuration / 2));
          if (coverPosition < effectiveStart || coverPosition >= effectiveStart + effectiveDuration) {
            throw new PermanentMediaError('Video cover position must be inside the selected trim range');
          }
          await run('ffmpeg', [
            '-y', '-ss', String(coverPosition), '-i', source,
            '-frames:v', '1', '-vf', 'scale=640:-1', '-q:v', '4', thumbnail,
          ]);
          outputMime = 'video/mp4';
        } else {
          if (!info.streams?.some(item => item.codec_type === 'audio')) throw new PermanentMediaError('Audio stream missing');
          output = join(dir, 'media.m4a');
          await run('ffmpeg', [
            '-y', '-i', source, '-map', '0:a:0', '-vn', '-map_metadata', '-1',
            '-c:a', 'aac', '-b:a', '128k', '-f', 'ipod', output,
          ]);
          outputMime = 'audio/mp4';
        }
      }

      const ext = outputMime === 'image/webp' ? 'webp' : outputMime === 'video/mp4' ? 'mp4' : 'm4a';
      const outputKey = 'processed/' + asset.owner_id + '/' + asset.id + '/media.' + ext;
      const outputStats = await fs.stat(output);
      await this.s3.send(new PutObjectCommand({
        Bucket: this.bucket, Key: outputKey, Body: createReadStream(output),
        ContentLength: outputStats.size, ContentType: outputMime,
        Metadata: { 'asset-id': asset.id, 'owner-id': asset.owner_id },
      }));
      generatedOutputKeys.push(outputKey);

      let thumbnailKey: string | null = null;
      if (thumbnail) {
        const thumbStats = await fs.stat(thumbnail);
        const thumbExt = thumbnail.endsWith('.jpg') ? 'jpg' : 'webp';
        thumbnailKey = 'processed/' + asset.owner_id + '/' + asset.id + '/thumbnail.' + thumbExt;
        await this.s3.send(new PutObjectCommand({
          Bucket: this.bucket, Key: thumbnailKey, Body: createReadStream(thumbnail),
          ContentLength: thumbStats.size, ContentType: thumbExt === 'jpg' ? 'image/jpeg' : 'image/webp',
          Metadata: { 'asset-id': asset.id, 'owner-id': asset.owner_id },
        }));
        generatedOutputKeys.push(thumbnailKey);
      }

      await this.db.query(
        "UPDATE media_assets SET status = 'READY', processed_object_key = $2, processed_mime_type = $3, thumbnail_object_key = $4, width = $5, height = $6, duration_seconds = $7, hls_playlist_object_key = $8, hls_encryption_key_object_key = $9, hls_object_prefix = $10, processed_at = NOW(), processing_error = NULL, updated_at = NOW() WHERE id = $1 AND status = 'PROCESSING'",
        [asset.id, outputKey, outputMime, thumbnailKey, width, height, duration, hlsPlaylistObjectKey, hlsEncryptionKeyObjectKey, hlsObjectPrefix],
      );
      return { assetId, status: 'READY', processedMimeType: outputMime };
    } catch (error) {
      await Promise.all(generatedOutputKeys.map(async key => {
        try { await this.s3.send(new DeleteObjectCommand({ Bucket: this.bucket, Key: key })); }
        catch { /* Keep the original processing error; lifecycle cleanup can retry orphan removal. */ }
      }));
      if (error instanceof PermanentMediaError || (error instanceof Error && error.message === 'MALWARE_DETECTED')) {
        await this.db.query(
          "UPDATE media_assets SET status = 'REJECTED', processing_error = $2, updated_at = NOW() WHERE id = $1 AND status = 'PROCESSING'",
          [asset.id, error.message === 'MALWARE_DETECTED' ? 'Security scan rejected this file' : 'Media validation or processing failed'],
        );
        return { assetId, status: 'REJECTED' };
      }
      await this.db.query(
        "UPDATE media_assets SET status = 'UPLOADED', processing_error = 'Temporary processing failure', updated_at = NOW() WHERE id = $1 AND status = 'PROCESSING'",
        [asset.id],
      );
      throw error;
    } finally {
      await fs.rm(dir, { recursive: true, force: true });
    }
  }
}
