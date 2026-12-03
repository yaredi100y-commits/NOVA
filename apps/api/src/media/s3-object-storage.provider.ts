import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  GetObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { ObjectStorageProvider } from './object-storage.provider';

@Injectable()
export class S3ObjectStorageProvider implements ObjectStorageProvider {
  private client?: S3Client;

  constructor(private readonly config: ConfigService) {}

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

  createUploadUrl(input: {
    bucket: string;
    key: string;
    contentType: string;
    metadata: Record<string, string>;
    expiresIn: number;
  }): Promise<string> {
    const command = new PutObjectCommand({
      Bucket: input.bucket,
      Key: input.key,
      ContentType: input.contentType,
      Metadata: input.metadata,
    });
    return getSignedUrl(this.s3(), command, {
      expiresIn: input.expiresIn,
      signableHeaders: new Set([
        'content-type',
        'x-amz-meta-owner-id',
        'x-amz-meta-asset-id',
      ]),
      unhoistableHeaders: new Set([
        'x-amz-meta-owner-id',
        'x-amz-meta-asset-id',
      ]),
    });
  }

  async headObject(input: { bucket: string; key: string }) {
    const result = await this.s3().send(new HeadObjectCommand({
      Bucket: input.bucket,
      Key: input.key,
    }));
    return {
      contentLength: result.ContentLength,
      contentType: result.ContentType,
      metadata: result.Metadata,
    };
  }

  createDownloadUrl(input: { bucket: string; key: string; expiresIn: number; responseContentDisposition?: string }): Promise<string> {
    const command = new GetObjectCommand({
      Bucket: input.bucket,
      Key: input.key,
      ...(input.responseContentDisposition
        ? { ResponseContentDisposition: input.responseContentDisposition }
        : {}),
    });
    return getSignedUrl(this.s3(), command, { expiresIn: input.expiresIn });
  }
}
