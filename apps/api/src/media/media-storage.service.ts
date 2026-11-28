import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { MediaAssetStatus, MediaPurpose } from '@prisma/client';
import {
  HeadObjectCommand,
  type HeadObjectCommandOutput,
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { randomUUID } from 'node:crypto';
import { PrismaService } from '../prisma/prisma.service';
import { CreateMediaUploadDto } from './dto/create-media-upload.dto';

const MIME_RULES: Record<string, { purpose: MediaPurpose[]; maxBytes: number; extension: string }> = {
  'image/jpeg': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'jpg' },
  'image/png': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'png' },
  'image/webp': { purpose: [MediaPurpose.AVATAR, MediaPurpose.COVER, MediaPurpose.CONTENT, MediaPurpose.THUMBNAIL], maxBytes: 10 * 1024 * 1024, extension: 'webp' },
  'video/mp4': { purpose: [MediaPurpose.CONTENT], maxBytes: 500 * 1024 * 1024, extension: 'mp4' },
  'video/webm': { purpose: [MediaPurpose.CONTENT], maxBytes: 500 * 1024 * 1024, extension: 'webm' },
  'audio/mpeg': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'mp3' },
  'audio/mp4': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'm4a' },
  'audio/ogg': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'ogg' },
  'audio/wav': { purpose: [MediaPurpose.CONTENT], maxBytes: 100 * 1024 * 1024, extension: 'wav' },
};

@Injectable()
export class MediaStorageService {
  private client?: S3Client;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {}

  private bucket(): string {
    const bucket = this.config.get<string>('S3_BUCKET');
    if (!bucket) throw new InternalServerErrorException('Media storage is not configured');
    return bucket;
  }

  private s3(): S3Client {
    if (this.client) return this.client;
    const accessKeyId = this.config.get<string>('S3_ACCESS_KEY_ID');
    const secretAccessKey = this.config.get<string>('S3_SECRET_ACCESS_KEY');
    if (!accessKeyId || !secretAccessKey) {
      throw new InternalServerErrorException('Media storage credentials are not configured');
    }
    this.client = new S3Client({
      region: this.config.get<string>('S3_REGION') ?? 'auto',
      endpoint: this.config.get<string>('S3_ENDPOINT') || undefined,
      forcePathStyle: this.config.get<string>('S3_FORCE_PATH_STYLE', 'true') === 'true',
      credentials: { accessKeyId, secretAccessKey },
    });
    return this.client;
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

    const bucket = this.bucket();
    const s3 = this.s3();
    const id = randomUUID();
    const objectKey = `users/${ownerId}/${input.purpose.toLowerCase()}/${id}.${rule.extension}`;
    const expiresAt = new Date(Date.now() + this.ttl('MEDIA_UPLOAD_URL_TTL_SECONDS', 300) * 1000);
    const filename = input.filename?.replaceAll('/', '').replaceAll(String.fromCharCode(92), '').replace(/[\u0000-\u001F\u007F]/g, '').trim().slice(0, 255) || null;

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
        expiresAt,
      },
      select: { id: true, purpose: true, status: true, mimeType: true, sizeBytes: true, expiresAt: true },
    });

    const command = new PutObjectCommand({
      Bucket: bucket,
      Key: objectKey,
      ContentType: mimeType,
      Metadata: { 'owner-id': ownerId, 'asset-id': id },
    });
    const uploadUrl = await getSignedUrl(s3, command, {
      expiresIn: this.ttl('MEDIA_UPLOAD_URL_TTL_SECONDS', 300),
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
    if (asset.status === MediaAssetStatus.UPLOADED || asset.status === MediaAssetStatus.READY) {
      return { id: asset.id, status: asset.status, purpose: asset.purpose };
    }
    if (asset.status !== MediaAssetStatus.PENDING) {
      throw new BadRequestException('This media upload cannot be completed');
    }
    if (asset.expiresAt.getTime() < Date.now()) {
      await this.prisma.mediaAsset.update({ where: { id: asset.id }, data: { status: MediaAssetStatus.REJECTED } });
      throw new BadRequestException('Upload session expired; create a new upload');
    }

    let head: HeadObjectCommandOutput;
    try {
      head = await this.s3().send(new HeadObjectCommand({
        Bucket: this.bucket(),
        Key: asset.objectKey,
      }));
    } catch {
      throw new BadRequestException('Uploaded object was not found in storage');
    }

    const valid =
      head.ContentLength === Number(asset.sizeBytes) &&
      head.ContentType?.toLowerCase() === asset.mimeType &&
      head.Metadata?.['owner-id'] === ownerId &&
      head.Metadata?.['asset-id'] === asset.id;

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
    return { id: asset.id, status: finalStatus, purpose: asset.purpose };
  }

  async assertReadyContentAsset(ownerId: string, objectKey: string, purpose: MediaPurpose = MediaPurpose.CONTENT) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: { ownerId, objectKey, purpose, status: MediaAssetStatus.READY },
      select: { id: true },
    });
    if (!asset) {
      throw new BadRequestException('Media must be uploaded, security-checked, and processed before it can be attached');
    }
  }

  async createDownloadUrl(ownerId: string, assetId: string) {
    const asset = await this.prisma.mediaAsset.findUnique({ where: { id: assetId } });
    if (!asset || asset.ownerId !== ownerId) throw new NotFoundException('Media asset not found');
    if (asset.status !== MediaAssetStatus.READY) {
      throw new ForbiddenException('Media is not available until security and processing checks are complete');
    }
    const command = new GetObjectCommand({ Bucket: this.bucket(), Key: asset.objectKey });
    const url = await getSignedUrl(this.s3(), command, {
      expiresIn: this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300),
    });
    return { url, expiresInSeconds: this.ttl('MEDIA_DOWNLOAD_URL_TTL_SECONDS', 300) };
  }
}
