import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { getSignedCookies, getSignedUrl as getCloudFrontSignedUrl } from '@aws-sdk/cloudfront-signer';
import { MediaAssetStatus, MediaPurpose } from '@prisma/client';
import { randomUUID } from 'node:crypto';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { PrismaService } from '../prisma/prisma.service';
import { CreateMediaUploadDto } from './dto/create-media-upload.dto';
import { OBJECT_STORAGE_PROVIDER, ObjectStorageProvider } from './object-storage.provider';

const MIME_RULES: Record<string, { purpose: MediaPurpose[]; maxBytes: number; extension: string }> = {
  'image/jpeg': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.AD_CREATIVE, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'jpg' },
  'image/png': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.AD_CREATIVE, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'png' },
  'image/webp': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.AD_CREATIVE, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'webp' },
  'video/mp4': { purpose: [MediaPurpose.CONTENT, MediaPurpose.AD_CREATIVE], maxBytes: 500 * 1024 * 1024, extension: 'mp4' },
  'video/webm': { purpose: [MediaPurpose.CONTENT, MediaPurpose.AD_CREATIVE], maxBytes: 500 * 1024 * 1024, extension: 'webm' },
  'audio/mpeg': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'mp3' },
  'audio/mp4': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'm4a' },
  'audio/ogg': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'ogg' },
  'audio/wav': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'wav' },
  'application/pdf': { purpose: [MediaPurpose.CONTENT], maxBytes: 20 * 1024 * 1024, extension: 'pdf' },
};

@Injectable()
export class MediaStorageService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
    @Inject(OBJECT_STORAGE_PROVIDER) private readonly storage: ObjectStorageProvider,
    @InjectQueue('media-processing') private readonly processingQueue: Queue,
  ) {}

  private bucket(): string {
    const bucket = this.config.get<string>('S3_BUCKET');
    if (!bucket) throw new InternalServerErrorException('Media storage is not configured');
    return bucket;
  }

  private ttl(name: string, fallback: number): number {
    const value = Number(this.config.get<string>(name) ?? fallback);
    return Number.isInteger(value) && value >= 60 && value <= 900 ? value : fallback;
  }

  async createUpload(ownerId: string, input: CreateMediaUploadDto) {
    const mimeType = input.mimeType.trim().toLowerCase();
    const rule = MIME_RULES[mimeType];
    if (!rule || !rule.purpose.includes(input.purpose)) {
      throw new BadRequestException('This file type is not allowed for the selected media purpose');
    }
    if (input.sizeBytes > rule.maxBytes) {
      throw new BadRequestException(`File exceeds the ${Math.floor(rule.maxBytes / (1024 * 1024))} MB limit`);
    }

    const hasTrimStart = input.trimStartSeconds !== undefined;
    const hasTrimEnd = input.trimEndSeconds !== undefined;
    if (hasTrimStart !== hasTrimEnd) {
      throw new BadRequestException('Both video trim start and end are required');
    }
    if (input.coverAtSeconds !== undefined && !mimeType.startsWith('video/')) {
      throw new BadRequestException('Video cover selection is supported for video uploads only');
    }
    if (hasTrimStart) {
      if (!mimeType.startsWith('video/')) {
        throw new BadRequestException('Trimming is supported for video uploads only');
      }
      if (input.trimEndSeconds! <= input.trimStartSeconds! ||
          input.trimEndSeconds! - input.trimStartSeconds! < 1) {
        throw new BadRequestException('Video trim range must be at least one second');
      }
    }

    const id = randomUUID();
    const objectKey = `users/${ownerId}/${input.purpose.toLowerCase()}/${id}.${rule.extension}`;
    const expiresAt = new Date(Date.now() + this.ttl('MEDIA_UPLOAD_URL_TTL_SECONDS', 300) * 1000);
    const filename = input.filename?.replaceAll('/', '').replaceAll(String.fromCharCode(92), '').replace(/[\u0000-\u001F\u007F]/g, '').trim().slice(0, 255) || null;

    const uploadUrl = await this.storage.createUploadUrl({
      bucket: this.bucket(),
      key: objectKey,
      contentType: mimeType,
      metadata: { 'owner-id': ownerId, 'asset-id': id },
      expiresIn: this.ttl('MEDIA_UPLOAD_URL_TTL_SECONDS', 300),
    });

    const asset = await this.prisma.mediaAsset.create({
      data: {
        id,
        ownerId,
        purpose: input.purpose,
        status: MediaAssetStatus.PENDING,
        objectKey,
        originalFilename: filename,
        mimeType,
        sizeBytes: BigInt(input.sizeBytes),
        trimStartSeconds: input.trimStartSeconds ?? null,
        trimEndSeconds: input.trimEndSeconds ?? null,
        coverAtSeconds: input.coverAtSeconds ?? null,
        expiresAt,
      },
      select: { id: true, purpose: true, status: true, objectKey: true, mimeType: true, sizeBytes: true, expiresAt: true },
    });

    return {
      asset: { ...asset, sizeBytes: asset.sizeBytes.toString() },
      uploadUrl,
      method: 'PUT',
      requiredHeaders: {
        'Content-Type': mimeType,
        'x-amz-meta-owner-id': ownerId,
        'x-amz-meta-asset-id': id,
      },
      instructions: 'Upload the file bytes directly to uploadUrl using PUT. Then call the completion endpoint.',
    };
  }

  async completeUpload(ownerId: string, assetId: string) {
    const asset = await this.prisma.mediaAsset.findUnique({ where: { id: assetId } });
    if (!asset || asset.ownerId !== ownerId) throw new NotFoundException('Media upload not found');
    if (asset.status === MediaAssetStatus.UPLOADED || asset.status === MediaAssetStatus.PROCESSING || asset.status === MediaAssetStatus.READY) {
      if (asset.status !== MediaAssetStatus.READY) await this.enqueueProcessing(asset.id, asset.expiresAt);
      return { id: asset.id, status: asset.status, purpose: asset.purpose };
    }
    if (asset.status !== MediaAssetStatus.PENDING) {
      throw new BadRequestException('This media upload cannot be completed');
    }
    let head: { contentLength?: number; contentType?: string; metadata?: Record<string, string> };
    try {
      head = await this.storage.headObject({ bucket: this.bucket(), key: asset.objectKey });
    } catch {
      throw new BadRequestException('Uploaded object was not found in storage');
    }

    const valid =
      head.contentLength === Number(asset.sizeBytes) &&
      head.contentType?.toLowerCase() === asset.mimeType &&
      head.metadata?.['owner-id'] === ownerId &&
      head.metadata?.['asset-id'] === asset.id;

    if (!valid) {
      await this.prisma.mediaAsset.update({
        where: { id: asset.id },
        data: { status: MediaAssetStatus.REJECTED },
      });
      throw new BadRequestException('Uploaded object metadata does not match the upload request');
    }

    const updated = await this.prisma.mediaAsset.updateMany({
      where: { id: asset.id, ownerId, status: MediaAssetStatus.PENDING },
      data: { status: MediaAssetStatus.UPLOADED, verifiedAt: new Date() },
    });
    let finalStatus: MediaAssetStatus = MediaAssetStatus.UPLOADED;
    if (updated.count !== 1) {
      const current = await this.prisma.mediaAsset.findUnique({ where: { id: asset.id } });
      if (current?.status !== MediaAssetStatus.UPLOADED && current?.status !== MediaAssetStatus.READY) {
        throw new BadRequestException('Upload state changed; retry the completion request');
      }
      finalStatus = current.status;
    }
    if (finalStatus !== MediaAssetStatus.READY) await this.enqueueProcessing(asset.id, asset.expiresAt);
    return { id: asset.id, status: finalStatus, purpose: asset.purpose };
  }

  private async enqueueProcessing(assetId: string, expiresAt: Date) {
    const delay = Math.max(0, expiresAt.getTime() - Date.now());
    await this.processingQueue.add(
      'process-media',
      { assetId },
      {
        jobId: assetId,
        delay,
        attempts: 8,
        backoff: { type: 'exponential', delay: 15000 },
        removeOnComplete: 1000,
        removeOnFail: 5000,
      },
    );
  }

  async getReadyContentAsset(ownerId: string, objectKey: string, purpose: MediaPurpose = MediaPurpose.CONTENT) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId,
        purpose,
        status: MediaAssetStatus.READY,
        OR: [{ objectKey }, { processedObjectKey: objectKey }],
      },
      select: {
        id: true,
        processedObjectKey: true,
        thumbnailObjectKey: true,
        durationSeconds: true,
        width: true,
        height: true,
      },
    });
    if (!asset?.processedObjectKey) {
      throw new BadRequestException('Media must be uploaded, security-checked, and processed before it can be attached');
    }
    return asset;
  }

  async assertReadyContentAsset(ownerId: string, objectKey: string, purpose: MediaPurpose = MediaPurpose.CONTENT) {
    const asset = await this.getReadyContentAsset(ownerId, objectKey, purpose);
    return asset.processedObjectKey;
  }

  async assertReadyThumbnailAsset(ownerId: string, objectKey: string) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId,
        status: MediaAssetStatus.READY,
        OR: [
          { purpose: MediaPurpose.THUMBNAIL, OR: [{ objectKey }, { processedObjectKey: objectKey }] },
          { purpose: MediaPurpose.CONTENT, thumbnailObjectKey: objectKey },
        ],
      },
      select: { id: true },
    });
    if (!asset) {
      throw new BadRequestException('Thumbnail must belong to a processed media asset');
    }
  }

  async getStatus(ownerId: string, assetId: string) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: { id: assetId, ownerId },
      select: {
        id: true, purpose: true, status: true, objectKey: true, mimeType: true,
        processedMimeType: true, sizeBytes: true, width: true, height: true,
        durationSeconds: true, createdAt: true, processedAt: true,
      },
    });
    if (!asset) throw new NotFoundException('Media asset not found');
    return { ...asset, sizeBytes: asset.sizeBytes.toString() };
  }



  private async createDeliveryUrl(key: string, expiresInSeconds: number): Promise<string> {
    const distributionUrl = this.config.get<string>('CDN_BASE_URL')?.trim();
    const keyPairId = this.config.get<string>('CDN_KEY_PAIR_ID')?.trim();
    const configuredPrivateKey = this.config.get<string>('CDN_PRIVATE_KEY');
    const hasAnyCdnSetting = Boolean(distributionUrl || keyPairId || configuredPrivateKey);
    if (!hasAnyCdnSetting) {
      return this.storage.createDownloadUrl({
        bucket: this.bucket(),
        key,
        expiresIn: expiresInSeconds,
      });
    }
    if (!distributionUrl || !keyPairId || !configuredPrivateKey) {
      throw new InternalServerErrorException('CDN signing is partially configured');
    }

    let base: URL;
    try {
      base = new URL(distributionUrl);
    } catch {
      throw new InternalServerErrorException('CDN base URL is invalid');
    }
    if (base.protocol !== 'https:' || base.username || base.password || base.search || base.hash) {
      throw new InternalServerErrorException('CDN base URL must be HTTPS without credentials, query, or fragment');
    }

    const privateKey = configuredPrivateKey.replace(/\\n/g, '\n');
    const encodedKey = key.split('/').map((part) => encodeURIComponent(part)).join('/');
    const url = `${base.origin}${base.pathname.replace(/\/$/, '')}/${encodedKey}`;
    const dateLessThan = new Date(Date.now() + expiresInSeconds * 1000).toISOString();
    try {
      return getCloudFrontSignedUrl({ url, keyPairId, privateKey, dateLessThan });
    } catch {
      throw new InternalServerErrorException('CDN URL signing failed');
    }
  }


  async createHlsPlaybackCredentials(playlistKey: string, objectPrefix: string) {
    const distributionUrl = this.config.get<string>('CDN_BASE_URL')?.trim();
    const keyPairId = this.config.get<string>('CDN_KEY_PAIR_ID')?.trim();
    const configuredPrivateKey = this.config.get<string>('CDN_PRIVATE_KEY');
    if (!distributionUrl || !keyPairId || !configuredPrivateKey) {
      throw new InternalServerErrorException('CloudFront playback signing is not configured');
    }
    const parts = objectPrefix.split('/');
    if (!objectPrefix.startsWith('processed/') || !objectPrefix.endsWith('/') ||
        parts.some((part, index) => part === '.' || part === '..' || (part === '' && index !== parts.length - 1)) ||
        playlistKey.slice(objectPrefix.length) !== 'index.m3u8' || !playlistKey.startsWith(objectPrefix)) {
      throw new InternalServerErrorException('HLS storage references are invalid');
    }
    let base: URL;
    try { base = new URL(distributionUrl); }
    catch { throw new InternalServerErrorException('CDN base URL is invalid'); }
    if (base.protocol !== 'https:' || base.username || base.password || base.search || base.hash) {
      throw new InternalServerErrorException('CDN base URL must be HTTPS without credentials, query, or fragment');
    }
    const expiresInSeconds = this.ttl('HLS_PLAYBACK_COOKIE_TTL_SECONDS', 300);
    const expiresAt = new Date(Date.now() + expiresInSeconds * 1000);
    const privateKey = configuredPrivateKey.replace(/\\n/g, '\n');
    const encodePath = (key: string) => key.split('/').map((part) => encodeURIComponent(part)).join('/');
    const basePath = base.pathname.replace(/\/+$/, '');
    const playlistUrl = `${base.origin}${basePath}/${encodePath(playlistKey)}`;
    const resource = `${base.origin}${basePath}/${encodePath(objectPrefix)}*`;
    const policy = JSON.stringify({ Statement: [{
      Resource: resource,
      Condition: { DateLessThan: { 'AWS:EpochTime': Math.floor(expiresAt.getTime() / 1000) } },
    }] });
    try {
      const cookies = getSignedCookies({ keyPairId, privateKey, policy });
      const cookieHeader = Object.entries(cookies).map(([name, value]) => `${name}=${value}`).join('; ');
      if (!cookieHeader) throw new Error('CloudFront signer returned no cookies');
      return { playbackType: 'HLS', playlistUrl, cookies, cookieHeader, expiresAt: expiresAt.toISOString(), expiresInSeconds };
    } catch {
      throw new InternalServerErrorException('CloudFront playback signing failed');
    }
  }

  async getReadyProfileImageAsset(ownerId: string, assetId: string, purpose: MediaPurpose) {
    if (purpose !== MediaPurpose.AVATAR && purpose !== MediaPurpose.COVER) {
      throw new BadRequestException('Invalid profile image purpose');
    }
    const asset = await this.prisma.mediaAsset.findFirst({
      where: { id: assetId, ownerId, purpose, status: MediaAssetStatus.READY },
      select: { processedObjectKey: true },
    });
    if (!asset?.processedObjectKey) {
      throw new BadRequestException('Profile image must finish security checks and processing before it can be attached');
    }
    return asset.processedObjectKey;
  }

  async createProfileImageDeliveryUrl(
    ownerId: string,
    processedObjectKey: string,
    purpose: MediaPurpose = MediaPurpose.AVATAR,
  ): Promise<string | null> {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId,
        purpose,
        status: MediaAssetStatus.READY,
        processedObjectKey,
      },
      select: { processedObjectKey: true },
    });
    if (!asset?.processedObjectKey) return null;
    const expiresInSeconds = this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300);
    return this.createDeliveryUrl(asset.processedObjectKey, expiresInSeconds);
  }

  async createContentDeliveryUrls(
    ownerId: string,
    processedMediaKey: string | null,
    thumbnailKey: string | null,
    includeMediaUrl = true,
  ) {
    if (!processedMediaKey) {
      throw new NotFoundException('Processed media not found');
    }

    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId,
        purpose: MediaPurpose.CONTENT,
        status: MediaAssetStatus.READY,
        processedObjectKey: processedMediaKey,
      },
      select: {
        processedObjectKey: true,
        processedMimeType: true,
        durationSeconds: true,
        thumbnailObjectKey: true,
      },
    });
    if (!asset?.processedObjectKey) {
      throw new NotFoundException('Processed media not found');
    }

    const expiresInSeconds = this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300);
    const expiresAt = new Date(Date.now() + expiresInSeconds * 1000);
    const mediaUrl = includeMediaUrl
      ? await this.createDeliveryUrl(asset.processedObjectKey, expiresInSeconds)
      : null;

    let thumbnailUrl: string | null = null;
    if (thumbnailKey) {
      const isGeneratedThumbnail = asset.thumbnailObjectKey === thumbnailKey;
      const separateThumbnail = isGeneratedThumbnail ? null : await this.prisma.mediaAsset.findFirst({
        where: {
          ownerId,
          purpose: MediaPurpose.THUMBNAIL,
          status: MediaAssetStatus.READY,
          processedObjectKey: thumbnailKey,
        },
        select: { processedObjectKey: true },
      });
      const verifiedThumbnailKey = isGeneratedThumbnail
        ? asset.thumbnailObjectKey
        : separateThumbnail?.processedObjectKey;
      if (!verifiedThumbnailKey) {
        throw new NotFoundException('Processed thumbnail not found');
      }
      thumbnailUrl = await this.createDeliveryUrl(verifiedThumbnailKey, expiresInSeconds);
    }

    return {
      mediaUrl,
      thumbnailUrl,
      mimeType: asset.processedMimeType,
      durationSeconds: asset.durationSeconds,
      expiresAt: expiresAt.toISOString(),
    };
  }

  async createContentDownloadUrl(ownerId: string, processedMediaKey: string) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId,
        purpose: MediaPurpose.CONTENT,
        status: MediaAssetStatus.READY,
        processedObjectKey: processedMediaKey,
      },
      select: { processedObjectKey: true, processedMimeType: true },
    });
    if (!asset?.processedObjectKey || !asset.processedMimeType?.startsWith('video/')) {
      throw new NotFoundException('Processed video not found');
    }

    const expiresInSeconds = this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300);
    const extension = asset.processedMimeType === 'video/webm' ? 'webm' : 'mp4';
    const url = await this.storage.createDownloadUrl({
      bucket: this.bucket(),
      key: asset.processedObjectKey,
      expiresIn: expiresInSeconds,
      responseContentDisposition: `attachment; filename="winna-video.${extension}"`,
    });
    return {
      url,
      expiresAt: new Date(Date.now() + expiresInSeconds * 1000).toISOString(),
      mimeType: asset.processedMimeType,
    };
  }

  async createDownloadUrl(ownerId: string, assetId: string) {
    const asset = await this.prisma.mediaAsset.findUnique({ where: { id: assetId } });
    if (!asset || asset.ownerId !== ownerId) throw new NotFoundException('Media asset not found');
    if (asset.status !== MediaAssetStatus.READY) {
      throw new ForbiddenException('Media is not available until security and processing checks are complete');
    }
    const expiresInSeconds = this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300);
    if (!asset.processedObjectKey) {
      throw new ForbiddenException('Original uploads are never available for download');
    }
    const url = await this.createDeliveryUrl(asset.processedObjectKey, expiresInSeconds);
    return { url, expiresInSeconds };
  }

  async createMessageAttachmentDownloadUrl(assetId: string): Promise<string> {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        id: assetId,
        purpose: MediaPurpose.CONTENT,
        status: MediaAssetStatus.READY,
        processedObjectKey: { not: null },
      },
      select: { processedObjectKey: true },
    });
    if (!asset?.processedObjectKey) throw new NotFoundException('Message attachment is not ready');
    return this.createDeliveryUrl(asset.processedObjectKey, this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300));
  }
}
