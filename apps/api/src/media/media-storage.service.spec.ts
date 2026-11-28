import { ForbiddenException } from '@nestjs/common';
import { MediaAssetStatus, MediaPurpose } from '@prisma/client';
import { MediaStorageService } from './media-storage.service';

describe('MediaStorageService profile media access', () => {
  const prisma = {
    mediaAsset: {
      findFirst: jest.fn(),
      findUnique: jest.fn(),
    },
  };
  const config = {
    get: jest.fn((key: string) => (key === 'S3_BUCKET' ? 'nova-private-test' : undefined)),
  };
  const storage = {
    createDownloadUrl: jest.fn().mockResolvedValue('https://private.example/signed-output'),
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
    ).rejects.toBeInstanceOf(ForbiddenException).catch(async () => {
      await expect(
        service.getReadyProfileImageAsset('user-1', 'asset-1', MediaPurpose.COVER),
      ).rejects.toThrow('finish security checks and processing');
    });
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
});
