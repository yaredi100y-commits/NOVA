import { MediaPurpose } from '@prisma/client';
import { ProfileService } from './profile.service';

describe('ProfileService profile images', () => {
  const prisma = {
    profile: {
      findUnique: jest.fn(),
      update: jest.fn(),
    },
  };
  const media = {
    getReadyProfileImageAsset: jest.fn(),
    createProfileImageDeliveryUrl: jest.fn(),
  };
  let service: ProfileService;

  const profileRow = {
    id: 'profile-1',
    userId: 'user-1',
    accountType: 'PERSONAL',
    displayName: 'WINNA User',
    username: 'winna_user',
    bio: null,
    avatarObjectKey: 'processed/user-1/avatar.webp',
    coverObjectKey: 'processed/user-1/cover.webp',
    preferredLanguage: 'en',
    isPrivate: false,
    createdAt: new Date('2026-01-01T00:00:00.000Z'),
    updatedAt: new Date('2026-01-01T00:00:00.000Z'),
  };

  beforeEach(() => {
    jest.clearAllMocks();
    service = new ProfileService(prisma as never, media as never);
    media.createProfileImageDeliveryUrl.mockImplementation(
      async (_ownerId: string, key: string) => `https://cdn.example/${key}`,
    );
  });

  it('returns signed image URLs without exposing storage object keys', async () => {
    prisma.profile.findUnique.mockResolvedValue(profileRow);

    const result = await service.getMyProfile('user-1');

    expect(result).toMatchObject({
      userId: 'user-1',
      avatarUrl: 'https://cdn.example/processed/user-1/avatar.webp',
      coverUrl: 'https://cdn.example/processed/user-1/cover.webp',
    });
    expect(result).not.toHaveProperty('avatarObjectKey');
    expect(result).not.toHaveProperty('coverObjectKey');
    expect(media.createProfileImageDeliveryUrl).toHaveBeenNthCalledWith(
      1,
      'user-1',
      profileRow.avatarObjectKey,
      MediaPurpose.AVATAR,
    );
    expect(media.createProfileImageDeliveryUrl).toHaveBeenNthCalledWith(
      2,
      'user-1',
      profileRow.coverObjectKey,
      MediaPurpose.COVER,
    );
  });

  it('attaches only a READY avatar asset owned by the signed-in user', async () => {
    media.getReadyProfileImageAsset.mockResolvedValue('processed/user-1/new-avatar.webp');
    prisma.profile.update.mockResolvedValue({
      ...profileRow,
      avatarObjectKey: 'processed/user-1/new-avatar.webp',
    });

    const result = await service.setProfileImage('user-1', MediaPurpose.AVATAR, 'asset-1');

    expect(media.getReadyProfileImageAsset).toHaveBeenCalledWith(
      'user-1',
      'asset-1',
      MediaPurpose.AVATAR,
    );
    expect(prisma.profile.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: 'user-1' },
        data: { avatarObjectKey: 'processed/user-1/new-avatar.webp' },
      }),
    );
    expect(result).toHaveProperty(
      'avatarUrl',
      'https://cdn.example/processed/user-1/new-avatar.webp',
    );
    expect(result).not.toHaveProperty('avatarObjectKey');
  });

  it('does not update the profile when media validation fails', async () => {
    media.getReadyProfileImageAsset.mockRejectedValue(new Error('Asset is not ready'));

    await expect(
      service.setProfileImage('user-1', MediaPurpose.COVER, 'asset-2'),
    ).rejects.toThrow('Asset is not ready');

    expect(prisma.profile.update).not.toHaveBeenCalled();
  });

  it('clears a cover image without changing the avatar', async () => {
    prisma.profile.update.mockResolvedValue({
      ...profileRow,
      coverObjectKey: null,
    });

    const result = await service.clearProfileImage('user-1', MediaPurpose.COVER);

    expect(prisma.profile.update).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: 'user-1' },
        data: { coverObjectKey: null },
      }),
    );
    expect(result).toHaveProperty('avatarUrl');
    expect(result).toHaveProperty('coverUrl', null);
  });
});
