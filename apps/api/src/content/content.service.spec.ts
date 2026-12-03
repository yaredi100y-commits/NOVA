import { ForbiddenException, NotFoundException } from '@nestjs/common';
import {
  ContentStatus,
  ContentType,
  ContentVisibility,
} from '@prisma/client';
import { ContentService } from './content.service';

describe('ContentService authorized video downloads', () => {
  const prisma = {
    contentItem: { findUnique: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    followRequest: { findFirst: jest.fn() },
    profile: { findUnique: jest.fn() },
    user: { findUnique: jest.fn() },
  };
  const follows = { canViewPrivateProfile: jest.fn() };
  const media = {
    createContentDownloadUrl: jest.fn(),
    createHlsPlaybackCredentials: jest.fn(),
  };
  let service: ContentService;

  const makeItem = (overrides: Record<string, unknown> = {}) => ({
    id: 'video-1',
    authorId: 'creator-1',
    type: ContentType.VIDEO,
    status: ContentStatus.PUBLISHED,
    visibility: ContentVisibility.PUBLIC,
    mediaObjectKey: 'processed/creator-1/video.mp4',
    publishedAt: new Date('2026-12-03T09:00:00.000Z'),
    thumbnailObjectKey: null,
    allowDownloads: true,
    author: { id: 'creator-1', status: 'ACTIVE', deletedAt: null },
    ...overrides,
  });

  beforeEach(() => {
    jest.clearAllMocks();
    follows.canViewPrivateProfile.mockResolvedValue(true);
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'ADULT' });
    prisma.mediaAsset.findFirst.mockResolvedValue({
      hlsPlaylistObjectKey: 'processed/creator-1/asset-1/hls/index.m3u8',
      hlsObjectPrefix: 'processed/creator-1/asset-1/hls/',
    });
    media.createHlsPlaybackCredentials.mockResolvedValue({
      playbackType: 'HLS',
      playlistUrl: 'https://cdn.example/processed/creator-1/asset-1/hls/index.m3u8',
      cookieHeader: 'CloudFront-Policy=temporary',
      expiresAt: '2026-12-03T09:05:00.000Z',
    });
    media.createContentDownloadUrl.mockResolvedValue({
      url: 'https://storage.example/signed-download',
      expiresAt: '2026-12-03T10:05:00.000Z',
      mimeType: 'video/mp4',
    });
    service = new ContentService(
      prisma as never,
      follows as never,
      media as never,
    );
  });

  it('allows a viewer when the creator enabled downloads', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());

    await expect(service.createAuthorizedDownload('viewer-1', 'video-1')).resolves.toEqual({
      url: 'https://storage.example/signed-download',
      expiresAt: '2026-12-03T10:05:00.000Z',
      mimeType: 'video/mp4',
    });
    expect(media.createContentDownloadUrl).toHaveBeenCalledWith(
      'creator-1',
      'processed/creator-1/video.mp4',
    );
  });

  it('blocks a viewer when the creator disabled downloads', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem({ allowDownloads: false }));

    await expect(
      service.createAuthorizedDownload('viewer-1', 'video-1'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(media.createContentDownloadUrl).not.toHaveBeenCalled();
  });

  it('allows the creator to download their own video even when public downloads are disabled', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem({ allowDownloads: false }));

    await expect(
      service.createAuthorizedDownload('creator-1', 'video-1'),
    ).resolves.toHaveProperty('url');
    expect(media.createContentDownloadUrl).toHaveBeenCalledTimes(1);
  });

  it('does not authorize unpublished content for another viewer', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ status: ContentStatus.DRAFT }),
    );

    await expect(
      service.createAuthorizedDownload('viewer-1', 'video-1'),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(media.createContentDownloadUrl).not.toHaveBeenCalled();
  });

  it('does not issue a download URL for non-video content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ type: ContentType.POST }),
    );

    await expect(
      service.createAuthorizedDownload('viewer-1', 'video-1'),
    ).rejects.toBeInstanceOf(NotFoundException);
    expect(media.createContentDownloadUrl).not.toHaveBeenCalled();
  });

  it('checks visibility before issuing a download URL', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ visibility: ContentVisibility.FOLLOWERS }),
    );
    prisma.followRequest.findFirst.mockResolvedValue(null);

    await expect(
      service.createAuthorizedDownload('viewer-1', 'video-1'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(media.createContentDownloadUrl).not.toHaveBeenCalled();
  });
});


describe('ContentService HLS playback authorization', () => {
  const prisma = {
    contentItem: { findUnique: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    followRequest: { findFirst: jest.fn() },
    profile: { findUnique: jest.fn() },
    user: { findUnique: jest.fn() },
  };
  const follows = { canViewPrivateProfile: jest.fn() };
  const media = { createHlsPlaybackCredentials: jest.fn() };
  let service: ContentService;

  const makeItem = (overrides: Record<string, unknown> = {}) => ({
    id: 'video-1',
    authorId: 'creator-1',
    type: ContentType.VIDEO,
    status: ContentStatus.PUBLISHED,
    visibility: ContentVisibility.PUBLIC,
    mediaObjectKey: 'processed/creator-1/video.mp4',
    publishedAt: new Date('2026-12-03T09:00:00.000Z'),
    author: { id: 'creator-1', status: 'ACTIVE', deletedAt: null },
    ...overrides,
  });

  beforeEach(() => {
    jest.clearAllMocks();
    follows.canViewPrivateProfile.mockResolvedValue(true);
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'ADULT' });
    prisma.mediaAsset.findFirst.mockResolvedValue({
      hlsPlaylistObjectKey: 'processed/creator-1/asset-1/hls/index.m3u8',
      hlsObjectPrefix: 'processed/creator-1/asset-1/hls/',
    });
    media.createHlsPlaybackCredentials.mockResolvedValue({
      playbackType: 'HLS',
      playlistUrl: 'https://cdn.example/processed/creator-1/asset-1/hls/index.m3u8',
      cookieHeader: 'CloudFront-Policy=temporary',
    });
    service = new ContentService(prisma as never, follows as never, media as never);
  });

  it('allows a guest to obtain scoped playback credentials for public content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());

    await expect(service.createPlaybackAuthorization(null, 'video-1')).resolves.toHaveProperty(
      'playbackType',
      'HLS',
    );
    expect(follows.canViewPrivateProfile).toHaveBeenCalledWith(null, 'creator-1');
    expect(media.createHlsPlaybackCredentials).toHaveBeenCalledWith(
      'processed/creator-1/asset-1/hls/index.m3u8',
      'processed/creator-1/asset-1/hls/',
    );
  });

  it('denies guest playback when the creator enables the 18+ restriction', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true });

    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('denies playback to an under-18 account when the creator enables the restriction', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'UNDER_18' });

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('denies playback when the viewer age band is unknown on a restricted profile', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true });
    prisma.user.findUnique.mockResolvedValue({ ageBand: null });

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('allows an adult account to play a restricted creator video', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'ADULT' });

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).resolves.toHaveProperty(
      'playbackType',
      'HLS',
    );
    expect(media.createHlsPlaybackCredentials).toHaveBeenCalledTimes(1);
  });

  it('denies guest playback of followers-only content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ visibility: ContentVisibility.FOLLOWERS }),
    );

    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('denies playback of private content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ visibility: ContentVisibility.PRIVATE }),
    );

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('denies guest playback when the creator profile is private', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    follows.canViewPrivateProfile.mockResolvedValue(false);

    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('allows an accepted follower to obtain playback credentials', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ visibility: ContentVisibility.FOLLOWERS }),
    );
    prisma.followRequest.findFirst.mockResolvedValue({ id: 'follow-1' });

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).resolves.toHaveProperty(
      'playbackType',
      'HLS',
    );
  });

  it('denies a non-follower from obtaining followers-only playback', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ visibility: ContentVisibility.FOLLOWERS }),
    );
    prisma.followRequest.findFirst.mockResolvedValue(null);

    await expect(service.createPlaybackAuthorization('viewer-1', 'video-1')).rejects.toBeInstanceOf(
      ForbiddenException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('does not issue playback credentials for unpublished or non-video content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ status: ContentStatus.DRAFT }),
    );
    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      NotFoundException,
    );

    prisma.contentItem.findUnique.mockResolvedValue(
      makeItem({ type: ContentType.POST }),
    );
    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });

  it('does not issue credentials until the HLS package is ready', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(makeItem());
    prisma.mediaAsset.findFirst.mockResolvedValue(null);

    await expect(service.createPlaybackAuthorization(null, 'video-1')).rejects.toBeInstanceOf(
      NotFoundException,
    );
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });
});
