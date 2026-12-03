import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { ContentStatus, ContentType, ContentVisibility, MediaPurpose } from '@prisma/client';
import { ContentService } from './content.service';

describe('ContentService HLS playback authorization', () => {
  const prisma = {
    contentItem: { findUnique: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    profile: { findUnique: jest.fn() },
    user: { findUnique: jest.fn() },
    followRequest: { findFirst: jest.fn() },
  };
  const follows = { canViewPrivateProfile: jest.fn() };
  const media = { createHlsPlaybackCredentials: jest.fn() };
  let service: ContentService;

  const video = (overrides: Record<string, unknown> = {}) => ({
    id: 'video-1',
    authorId: 'creator-1',
    type: ContentType.VIDEO,
    status: ContentStatus.PUBLISHED,
    publishedAt: new Date('2026-12-03T10:00:00.000Z'),
    visibility: ContentVisibility.PUBLIC,
    mediaObjectKey: 'processed/creator-1/asset-1/media.mp4',
    author: { id: 'creator-1', status: 'ACTIVE', deletedAt: null },
    ...overrides,
  });

  beforeEach(() => {
    jest.clearAllMocks();
    prisma.contentItem.findUnique.mockResolvedValue(video());
    prisma.mediaAsset.findFirst.mockResolvedValue({
      hlsPlaylistObjectKey: 'processed/creator-1/asset-1/hls/index.m3u8',
      hlsObjectPrefix: 'processed/creator-1/asset-1/hls/',
    });
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: false });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'ADULT' });
    follows.canViewPrivateProfile.mockResolvedValue(true);
    media.createHlsPlaybackCredentials.mockResolvedValue({ playbackType: 'HLS', playlistUrl: 'https://cdn.example/index.m3u8' });
    service = new ContentService(prisma as never, follows as never, media as never);
  });

  it('allows a guest to play a public video on a public, non-age-restricted profile', async () => {
    await expect(service.createPlaybackAuthorization(null, 'video-1')).resolves.toMatchObject({ playbackType: 'HLS' });
    expect(prisma.profile.findUnique).toHaveBeenCalledWith({
      where: { userId: 'creator-1' },
      select: { isAgeRestricted: true, isPrivate: true },
    });
    expect(prisma.mediaAsset.findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: expect.objectContaining({ ownerId: 'creator-1', purpose: MediaPurpose.CONTENT, status: 'READY' }),
    }));
  });

  it('blocks guests from age-restricted profiles', async () => {
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true, isPrivate: false });
    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();
  });

  it('blocks guests from private profiles and non-public posts', async () => {
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: true });
    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: false });
    prisma.contentItem.findUnique.mockResolvedValue(video({ visibility: ContentVisibility.FOLLOWERS }));
    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();
  });

  it('blocks playback when the video has no ready HLS package', async () => {
    prisma.mediaAsset.findFirst.mockResolvedValue(null);
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(NotFoundException);
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('does not authorize drafts, non-video content, or inactive authors', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video({ status: ContentStatus.DRAFT }));
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(NotFoundException);
    prisma.contentItem.findUnique.mockResolvedValue(video({ type: ContentType.POST }));
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(NotFoundException);
    prisma.contentItem.findUnique.mockResolvedValue(video({ author: { id: 'creator-1', status: 'SUSPENDED', deletedAt: null } }));
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(NotFoundException);
  });

  it('blocks authenticated viewers whose age is unknown or below the adult band', async () => {
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true, isPrivate: false });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'TEEN' });
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();

    prisma.user.findUnique.mockResolvedValue({ ageBand: null });
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();
  });

  it('allows an accepted follower to play followers-only content on a private profile', async () => {
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: true });
    prisma.contentItem.findUnique.mockResolvedValue(video({ visibility: ContentVisibility.FOLLOWERS }));
    follows.canViewPrivateProfile.mockResolvedValue(true);
    prisma.followRequest.findFirst.mockResolvedValue({ id: 'follow-1' });

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).resolves.toMatchObject({ playbackType: 'HLS' });
    expect(prisma.followRequest.findFirst).toHaveBeenCalledWith({
      where: { senderId: 'viewer-1', recipientId: 'creator-1', status: 'ACCEPTED' },
      select: { id: true },
    });
  });

  it('blocks non-followers from private profiles and followers-only content', async () => {
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: true });
    follows.canViewPrivateProfile.mockResolvedValue(false);
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();

    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false, isPrivate: false });
    follows.canViewPrivateProfile.mockResolvedValue(true);
    prisma.contentItem.findUnique.mockResolvedValue(video({ visibility: ContentVisibility.FOLLOWERS }));
    prisma.followRequest.findFirst.mockResolvedValue(null);
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.mediaAsset.findFirst).not.toHaveBeenCalled();
  });

  it('allows the creator to play their own private video without follower checks', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video({ visibility: ContentVisibility.PRIVATE }));
    await expect(service.createPlaybackAuthorization('creator-1', 'video-1')).resolves.toMatchObject({ playbackType: 'HLS' });
    expect(prisma.profile.findUnique).not.toHaveBeenCalled();
    expect(follows.canViewPrivateProfile).not.toHaveBeenCalled();
  });
});
