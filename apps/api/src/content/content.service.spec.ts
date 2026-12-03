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
    profile: { findUnique: jest.fn() },
    user: { findUnique: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    followRequest: { findFirst: jest.fn() },
  };
  const follows = { canViewPrivateProfile: jest.fn() };
  const media = { createContentDownloadUrl: jest.fn(), createHlsPlaybackCredentials: jest.fn() };
  let service: ContentService;

  const makeItem = (overrides: Record<string, unknown> = {}) => ({
    id: 'video-1',
    authorId: 'creator-1',
    type: ContentType.VIDEO,
    status: ContentStatus.PUBLISHED,
    visibility: ContentVisibility.PUBLIC,
    mediaObjectKey: 'processed/creator-1/video.mp4',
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
    media.createHlsPlaybackCredentials.mockResolvedValue({ playbackType: 'HLS', playlistUrl: 'https://cdn.example/hls/index.m3u8' });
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
    profile: { findUnique: jest.fn() },
    user: { findUnique: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    followRequest: { findFirst: jest.fn() },
  };
  const follows = { canViewPrivateProfile: jest.fn() };
  const media = { createHlsPlaybackCredentials: jest.fn() };
  let service: ContentService;
  const video = (overrides: Record<string, unknown> = {}) => ({
    id: 'video-hls',
    authorId: 'creator-1',
    type: ContentType.VIDEO,
    status: ContentStatus.PUBLISHED,
    publishedAt: new Date(),
    visibility: ContentVisibility.PUBLIC,
    mediaObjectKey: 'processed/creator-1/video.mp4',
    author: { id: 'creator-1', status: 'ACTIVE', deletedAt: null },
    ...overrides,
  });
  beforeEach(() => {
    jest.clearAllMocks();
    follows.canViewPrivateProfile.mockResolvedValue(true);
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: false });
    prisma.user.findUnique.mockResolvedValue({ ageBand: 'ADULT' });
    prisma.mediaAsset.findFirst.mockResolvedValue({
      hlsPlaylistObjectKey: 'processed/creator-1/asset/hls/index.m3u8',
      hlsObjectPrefix: 'processed/creator-1/asset/hls/',
    });
    media.createHlsPlaybackCredentials.mockResolvedValue({ playbackType: 'HLS' });
    service = new ContentService(prisma as never, follows as never, media as never);
  });
  it('authorizes a guest only for public content and a READY HLS package', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video());
    await expect(service.createPlaybackAuthorization(null, 'video-hls')).resolves.toEqual({ playbackType: 'HLS' });
    expect(media.createHlsPlaybackCredentials).toHaveBeenCalledWith(
      'processed/creator-1/asset/hls/index.m3u8', 'processed/creator-1/asset/hls/',
    );
  });
  it('keeps the 18+ profile gate active for guest playback', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video());
    prisma.profile.findUnique.mockResolvedValue({ isAgeRestricted: true });
    await expect(service.createPlaybackAuthorization(null, 'video-hls')).rejects.toBeInstanceOf(ForbiddenException);
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });
  it('rejects playback when HLS package is not READY', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video());
    prisma.mediaAsset.findFirst.mockResolvedValue(null);
    await expect(service.createPlaybackAuthorization(null, 'video-hls')).rejects.toBeInstanceOf(NotFoundException);
    expect(media.createHlsPlaybackCredentials).not.toHaveBeenCalled();
  });
  it('rejects unpublished or non-video content', async () => {
    prisma.contentItem.findUnique.mockResolvedValue(video({ status: ContentStatus.DRAFT }));
    await expect(service.createPlaybackAuthorization('viewer-1', 'video-hls')).rejects.toBeInstanceOf(NotFoundException);
  });
});
