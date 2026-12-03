import { BadRequestException, ForbiddenException, InternalServerErrorException, NotFoundException } from '@nestjs/common';
import { MediaAssetStatus, MediaPurpose } from '@prisma/client';
import { MediaStorageService } from './media-storage.service';

describe('MediaStorageService profile media access', () => {
  const prisma = {
    mediaAsset: {
      findFirst: jest.fn(),
      findUnique: jest.fn(),
      updateMany: jest.fn(),
    },
  };
  const config = {
    get: jest.fn((key: string) => (key === 'S3_BUCKET' ? 'nova-private-test' : undefined)),
  };
  const storage = {
    createDownloadUrl: jest.fn().mockResolvedValue('https://private.example/signed-output'),
    headObject: jest.fn(),
  };
  const queue = { add: jest.fn().mockResolvedValue({ id: 'asset-1' }) };

  let service: MediaStorageService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new MediaStorageService(
      prisma as never,
      config as never,
      storage as never,
      queue as never,
    );
  });

  it('returns a processed avatar key only for the matching owner, asset and purpose', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue({
      processedObjectKey: 'processed/user-1/avatar.webp',
    });

    await expect(
      service.getReadyProfileImageAsset('user-1', 'asset-1', MediaPurpose.AVATAR),
    ).resolves.toBe('processed/user-1/avatar.webp');

    expect(prisma.mediaAsset.findFirst).toHaveBeenCalledWith({
      where: {
        id: 'asset-1',
        ownerId: 'user-1',
        purpose: MediaPurpose.AVATAR,
        status: MediaAssetStatus.READY,
      },
      select: { processedObjectKey: true },
    });
  });

  it('rejects a profile image that is not READY or has no processed output', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue({ processedObjectKey: null });

    await expect(
      service.getReadyProfileImageAsset('user-1', 'asset-1', MediaPurpose.COVER),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('returns null rather than signing a profile key that is not owned and READY', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue(null);

    await expect(
      service.createProfileImageDeliveryUrl(
        'user-1',
        'processed/another-user/avatar.webp',
        MediaPurpose.AVATAR,
      ),
    ).resolves.toBeNull();

    expect(storage.createDownloadUrl).not.toHaveBeenCalled();
  });

  it('signs only the verified processed profile image', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue({
      processedObjectKey: 'processed/user-1/cover.webp',
    });

    await expect(
      service.createProfileImageDeliveryUrl(
        'user-1',
        'processed/user-1/cover.webp',
        MediaPurpose.COVER,
      ),
    ).resolves.toBe('https://private.example/signed-output');

    expect(storage.createDownloadUrl).toHaveBeenCalledWith({
      bucket: 'nova-private-test',
      key: 'processed/user-1/cover.webp',
      expiresIn: 300,
    });
  });

  it('never falls back to the original upload when a READY asset lacks processed output', async () => {
    prisma.mediaAsset.findUnique.mockResolvedValue({
      id: 'asset-1',
      ownerId: 'user-1',
      status: MediaAssetStatus.READY,
      objectKey: 'users/user-1/avatar/original.jpg',
      processedObjectKey: null,
    });

    await expect(
      service.createDownloadUrl('user-1', 'asset-1'),
    ).rejects.toBeInstanceOf(ForbiddenException);

    expect(storage.createDownloadUrl).not.toHaveBeenCalled();
  });

  it('does not disclose or sign another user media asset', async () => {
    prisma.mediaAsset.findUnique.mockResolvedValue({
      id: 'asset-2',
      ownerId: 'another-user',
      status: MediaAssetStatus.READY,
      processedObjectKey: 'processed/another-user/asset-2/media.webp',
    });

    await expect(
      service.createDownloadUrl('user-1', 'asset-2'),
    ).rejects.toBeInstanceOf(NotFoundException);

    expect(storage.createDownloadUrl).not.toHaveBeenCalled();
  });

  it('does not issue a download URL before security processing is READY', async () => {
    prisma.mediaAsset.findUnique.mockResolvedValue({
      id: 'asset-3',
      ownerId: 'user-1',
      status: MediaAssetStatus.PROCESSING,
      processedObjectKey: 'processed/user-1/asset-3/media.mp4',
    });

    await expect(
      service.createDownloadUrl('user-1', 'asset-3'),
    ).rejects.toBeInstanceOf(ForbiddenException);

    expect(storage.createDownloadUrl).not.toHaveBeenCalled();
  });

  it('scopes processing status lookups to the authenticated owner', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue(null);

    await expect(
      service.getStatus('user-1', 'asset-owned-by-someone-else'),
    ).rejects.toBeInstanceOf(NotFoundException);

    expect(prisma.mediaAsset.findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: { id: 'asset-owned-by-someone-else', ownerId: 'user-1' },
    }));
  });
});

describe('MediaStorageService processing queue integration contract', () => {
  const expiresAt = new Date(Date.now() + 5 * 60 * 1000);
  const prisma = {
    mediaAsset: {
      findUnique: jest.fn(),
      updateMany: jest.fn(),
      update: jest.fn(),
    },
  };
  const config = {
    get: jest.fn((key: string) => (key === 'S3_BUCKET' ? 'nova-private-test' : undefined)),
  };
  const storage = {
    headObject: jest.fn(),
  };
  const queue = { add: jest.fn().mockResolvedValue({ id: 'asset-1' }) };

  let service: MediaStorageService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new MediaStorageService(
      prisma as never,
      config as never,
      storage as never,
      queue as never,
    );
  });

  it('enqueues the worker job only after validating the uploaded object', async () => {
    prisma.mediaAsset.findUnique.mockResolvedValue({
      id: 'asset-1',
      ownerId: 'user-1',
      purpose: MediaPurpose.CONTENT,
      status: MediaAssetStatus.PENDING,
      objectKey: 'users/user-1/content/asset-1.mp4',
      mimeType: 'video/mp4',
      sizeBytes: BigInt(1024),
      expiresAt,
    });
    storage.headObject.mockResolvedValue({
      contentLength: 1024,
      contentType: 'video/mp4',
      metadata: { 'owner-id': 'user-1', 'asset-id': 'asset-1' },
    });
    prisma.mediaAsset.updateMany.mockResolvedValue({ count: 1 });

    await expect(service.completeUpload('user-1', 'asset-1')).resolves.toEqual({
      id: 'asset-1',
      status: MediaAssetStatus.UPLOADED,
      purpose: MediaPurpose.CONTENT,
    });

    expect(queue.add).toHaveBeenCalledWith(
      'process-media',
      { assetId: 'asset-1' },
      expect.objectContaining({
        jobId: 'asset-1',
        delay: expect.any(Number),
        attempts: 8,
        backoff: { type: 'exponential', delay: 15000 },
      }),
    );
    expect(queue.add.mock.calls[0][2].delay).toBeGreaterThan(0);
  });

  it('does not enqueue an asset whose uploaded object metadata fails verification', async () => {
    prisma.mediaAsset.findUnique.mockResolvedValue({
      id: 'asset-1',
      ownerId: 'user-1',
      purpose: MediaPurpose.CONTENT,
      status: MediaAssetStatus.PENDING,
      objectKey: 'users/user-1/content/asset-1.mp4',
      mimeType: 'video/mp4',
      sizeBytes: BigInt(1024),
      expiresAt,
    });
    storage.headObject.mockResolvedValue({
      contentLength: 1024,
      contentType: 'video/mp4',
      metadata: { 'owner-id': 'another-user', 'asset-id': 'asset-1' },
    });

    await expect(
      service.completeUpload('user-1', 'asset-1'),
    ).rejects.toBeInstanceOf(BadRequestException);

    expect(queue.add).not.toHaveBeenCalled();
  });
});

describe('MediaStorageService upload response contract', () => {
  it('returns the original object key required by the mobile content publishing flow', async () => {
    const objectKey = 'users/user-1/content/asset-1.mp4';
    const prisma = {
      mediaAsset: {
        create: jest.fn().mockResolvedValue({
          id: 'asset-1',
          purpose: MediaPurpose.CONTENT,
          status: MediaAssetStatus.PENDING,
          objectKey,
          mimeType: 'video/mp4',
          sizeBytes: BigInt(1024),
          expiresAt: new Date('2026-12-02T10:00:00.000Z'),
        }),
      },
    };
    const config = {
      get: jest.fn((key: string) => key === 'S3_BUCKET' ? 'nova-private-test' : undefined),
    };
    const storage = {
      createUploadUrl: jest.fn().mockResolvedValue('https://storage.example/upload'),
    };
    const queue = { add: jest.fn() };
    const service = new MediaStorageService(
      prisma as never,
      config as never,
      storage as never,
      queue as never,
    );

    const result = await service.createUpload('user-1', {
      purpose: MediaPurpose.CONTENT,
      mimeType: 'video/mp4',
      sizeBytes: 1024,
      filename: 'clip.mp4',
    });

    expect(result.asset).toEqual(expect.objectContaining({
      id: 'asset-1',
      objectKey,
      purpose: MediaPurpose.CONTENT,
      status: MediaAssetStatus.PENDING,
    }));
    expect(prisma.mediaAsset.create).toHaveBeenCalledWith(expect.objectContaining({
      select: expect.objectContaining({ objectKey: true }),
    }));
    expect(result.uploadUrl).toBe('https://storage.example/upload');
  });
});


describe('MediaStorageService authorized content downloads', () => {
  const prisma = {
    mediaAsset: { findFirst: jest.fn() },
  };
  const config = {
    get: jest.fn((key: string) => key === 'S3_BUCKET' ? 'nova-private-test' : undefined),
  };
  const storage = {
    createDownloadUrl: jest.fn().mockResolvedValue('https://storage.example/attachment'),
  };
  const queue = { add: jest.fn() };
  let service: MediaStorageService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new MediaStorageService(
      prisma as never,
      config as never,
      storage as never,
      queue as never,
    );
  });

  it('creates a short-lived attachment URL only for a ready processed video', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue({
      processedObjectKey: 'processed/creator/video.mp4',
      processedMimeType: 'video/mp4',
    });

    const result = await service.createContentDownloadUrl(
      'creator-1',
      'processed/creator/video.mp4',
    );

    expect(result.url).toBe('https://storage.example/attachment');
    expect(result.mimeType).toBe('video/mp4');
    expect(new Date(result.expiresAt).getTime()).toBeGreaterThan(Date.now());
    expect(storage.createDownloadUrl).toHaveBeenCalledWith({
      bucket: 'nova-private-test',
      key: 'processed/creator/video.mp4',
      expiresIn: 300,
      responseContentDisposition: 'attachment; filename="winna-video.mp4"',
    });
  });

  it('rejects media that is not a ready processed video', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue(null);

    await expect(
      service.createContentDownloadUrl('creator-1', 'unverified/video.mp4'),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(storage.createDownloadUrl).not.toHaveBeenCalled();
  });
});

describe('MediaStorageService HLS signed playback cookies', () => {
  const prisma = { mediaAsset: { findFirst: jest.fn(), findUnique: jest.fn(), updateMany: jest.fn() } };
  const config = { get: jest.fn((key: string) => ({
    CDN_BASE_URL: 'https://cdn.example',
    CDN_KEY_PAIR_ID: 'K123456',
    CDN_PRIVATE_KEY: 'invalid-test-private-key',
    HLS_PLAYBACK_COOKIE_TTL_SECONDS: '300',
    S3_BUCKET: 'private-test',
  } as Record<string, string>)[key]) };
  const storage = { createDownloadUrl: jest.fn(), headObject: jest.fn() };
  const queue = { add: jest.fn() };
  let service: MediaStorageService;
  beforeEach(() => {
    jest.clearAllMocks();
    service = new MediaStorageService(prisma as never, config as never, storage as never, queue as never);
  });
  it('rejects unsafe object prefixes before signing', async () => {
    await expect(service.createHlsPlaybackCredentials(
      'processed/user/../private/index.m3u8', 'processed/user/../private/',
    )).rejects.toBeInstanceOf(InternalServerErrorException);
  });
  it('requires HTTPS CDN configuration', async () => {
    config.get.mockImplementation((key: string) => key === 'CDN_BASE_URL' ? 'http://cdn.example' : ({
      CDN_KEY_PAIR_ID: 'K123456', CDN_PRIVATE_KEY: 'invalid-test-private-key',
    } as Record<string,string>)[key]);
    await expect(service.createHlsPlaybackCredentials(
      'processed/user/hls/index.m3u8', 'processed/user/hls/',
    )).rejects.toBeInstanceOf(InternalServerErrorException);
  });
});
