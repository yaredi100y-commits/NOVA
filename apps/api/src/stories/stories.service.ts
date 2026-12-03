import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { FollowRequestStatus, MediaAssetStatus, MediaPurpose, StoryExpiry } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { MediaStorageService } from '../media/media-storage.service';
import { CreateStoryDto } from './dto/create-story.dto';

@Injectable()
export class StoriesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaStorageService,
  ) {}

  private expiryDate(publishedAt: Date, expiry: StoryExpiry): Date {
    const result = new Date(publishedAt);
    if (expiry === StoryExpiry.ONE_DAY) {
      result.setTime(result.getTime() + 24 * 60 * 60 * 1000);
    } else if (expiry === StoryExpiry.THREE_DAYS) {
      result.setTime(result.getTime() + 3 * 24 * 60 * 60 * 1000);
    } else if (expiry === StoryExpiry.ONE_WEEK) {
      result.setTime(result.getTime() + 7 * 24 * 60 * 60 * 1000);
    } else {
      throw new BadRequestException('Unsupported Story expiry period');
    }
    return result;
  }

  private async present(story: {
    id: string;
    userId: string;
    mediaAssetId: string;
    caption: string | null;
    expiry: StoryExpiry;
    publishedAt: Date;
    expiresAt: Date;
    mediaAsset: { processedObjectKey: string | null; thumbnailObjectKey: string | null; mimeType: string };
    user: { profile: { displayName: string; username: string; avatarObjectKey: string | null } | null };
  }, hasViewed = false, isOwner = false, viewCount = 0, isLive = false) {
    if (!story.mediaAsset.processedObjectKey) throw new NotFoundException('Story media is unavailable');
    const delivery = await this.media.createContentDeliveryUrls(
      story.userId,
      story.mediaAsset.processedObjectKey,
      story.mediaAsset.thumbnailObjectKey,
      !story.mediaAsset.mimeType.startsWith('video/'),
    );
    const avatarUrl = story.user.profile?.avatarObjectKey
      ? await this.media.createProfileImageDeliveryUrl(
          story.userId,
          story.user.profile.avatarObjectKey,
          MediaPurpose.AVATAR,
        )
      : null;
    return {
      id: story.id,
      userId: story.userId,
      hasViewed,
      isOwner,
      viewCount,
      caption: story.caption,
      expiry: story.expiry,
      publishedAt: story.publishedAt,
      expiresAt: story.expiresAt,
      remainingMilliseconds: Math.max(0, story.expiresAt.getTime() - Date.now()),
      // Never expose the legacy MP4 delivery URL for Story videos; video playback must use the authorized HLS route.
      mediaUrl: story.mediaAsset.mimeType.startsWith('video/') ? null : delivery.mediaUrl,
      thumbnailUrl: delivery.thumbnailUrl,
      mimeType: story.mediaAsset.mimeType,
      profile: story.user.profile
        ? {
            displayName: story.user.profile.displayName,
            username: story.user.profile.username,
            avatarUrl,
            isLive,
          }
        : null,
    };
  }

  async create(userId: string, dto: CreateStoryDto) {
    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        id: dto.mediaAssetId,
        ownerId: userId,
        purpose: MediaPurpose.CONTENT,
        status: MediaAssetStatus.READY,
      },
      select: { id: true, mimeType: true, processedObjectKey: true },
    });
    if (!asset?.processedObjectKey) {
      throw new BadRequestException('Story media must be uploaded and fully processed first');
    }
    if (!asset.mimeType.startsWith('image/') && !asset.mimeType.startsWith('video/')) {
      throw new BadRequestException('Stories support image and video media only');
    }

    const expiry = dto.expiry ?? StoryExpiry.ONE_DAY;
    const publishedAt = new Date();
    const expiresAt = this.expiryDate(publishedAt, expiry);
    const story = await this.prisma.story.create({
      data: {
        userId,
        mediaAssetId: asset.id,
        caption: dto.caption?.trim() || null,
        expiry,
        publishedAt,
        expiresAt,
      },
      include: {
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true, mimeType: true } },
        user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    return this.present(story);
  }

  async mine(userId: string) {
    const now = new Date();
    const stories = await this.prisma.story.findMany({
      where: { userId, expiresAt: { gt: now } },
      orderBy: { publishedAt: 'desc' },
      include: {
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true, mimeType: true } },
        user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    const [counts, activeSessions] = await Promise.all([
      this.prisma.storyView.groupBy({
        by: ['storyId'],
        where: { storyId: { in: stories.map((story) => story.id) } },
        _count: { _all: true },
      }),
      this.prisma.liveSession.findMany({
        where: { userId, status: 'LIVE' },
        select: { userId: true },
      }),
    ]);
    const isLive = activeSessions.length > 0;
    const countByStory = new Map(counts.map((item) => [item.storyId, item._count._all] as const));
    return Promise.all(stories.map((story) =>
      this.present(story, false, true, countByStory.get(story.id) ?? 0, isLive),
    ));
  }

  async feed(viewerId: string) {
    const follows = await this.prisma.followRequest.findMany({
      where: { senderId: viewerId, status: FollowRequestStatus.ACCEPTED },
      select: { recipientId: true },
    });
    const blocked = await this.prisma.block.findMany({
      where: { OR: [{ blockerId: viewerId }, { blockedId: viewerId }] },
      select: { blockerId: true, blockedId: true },
    });
    const blockedIds = [...new Set(blocked.flatMap((item) => [item.blockerId, item.blockedId]))]
      .filter((id) => id !== viewerId);
    const visibleUserIds = [viewerId, ...follows.map((item) => item.recipientId)]
      .filter((id) => !blockedIds.includes(id));

    const stories = await this.prisma.story.findMany({
      where: {
        userId: { in: visibleUserIds },
        expiresAt: { gt: new Date() },
        user: { status: 'ACTIVE', deletedAt: null },
      },
      orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
      take: 100,
      include: {
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true, mimeType: true } },
        user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    const [viewed, counts, activeSessions] = await Promise.all([this.prisma.storyView.findMany({
      where: { viewerId, storyId: { in: stories.map((story) => story.id) } },
      select: { storyId: true },
    }), this.prisma.storyView.groupBy({
      by: ['storyId'],
      where: { storyId: { in: stories.map((story) => story.id) } },
      _count: { _all: true },
    }), this.prisma.liveSession.findMany({
      where: { userId: { in: visibleUserIds }, status: 'LIVE' },
      select: { userId: true },
    })]);
    const countByStory = new Map(counts.map((item) => [item.storyId, item._count._all] as const));
    const viewedIds = new Set(viewed.map((item) => item.storyId));
    const liveUserIds = new Set(activeSessions.map((item) => item.userId));
    return Promise.all(stories.map((story) => this.present(story, viewedIds.has(story.id), story.userId === viewerId, countByStory.get(story.id) ?? 0, liveUserIds.has(story.userId))));
  }

  async createPlaybackAuthorization(viewerId: string, storyId: string) {
    const story = await this.prisma.story.findFirst({
      where: {
        id: storyId,
        expiresAt: { gt: new Date() },
        user: { status: 'ACTIVE', deletedAt: null },
      },
      select: {
        id: true,
        userId: true,
        mediaAsset: {
          select: {
            status: true,
            purpose: true,
            mimeType: true,
            processedObjectKey: true,
            hlsPlaylistObjectKey: true,
            hlsObjectPrefix: true,
          },
        },
      },
    });
    if (!story) throw new NotFoundException('Story not found or expired');

    if (story.userId !== viewerId) {
      const [follow, block] = await Promise.all([
        this.prisma.followRequest.findFirst({
          where: { senderId: viewerId, recipientId: story.userId, status: FollowRequestStatus.ACCEPTED },
          select: { id: true },
        }),
        this.prisma.block.findFirst({
          where: {
            OR: [
              { blockerId: viewerId, blockedId: story.userId },
              { blockerId: story.userId, blockedId: viewerId },
            ],
          },
          select: { id: true },
        }),
      ]);
      if (!follow || block) throw new ForbiddenException('You cannot view this Story');
    }

    const asset = story.mediaAsset;
    if (
      asset.status !== MediaAssetStatus.READY ||
      asset.purpose !== MediaPurpose.CONTENT ||
      !asset.mimeType.startsWith('video/') ||
      !asset.processedObjectKey ||
      !asset.hlsPlaylistObjectKey ||
      !asset.hlsObjectPrefix
    ) {
      throw new NotFoundException('Secure Story video is not ready');
    }

    return this.media.createHlsPlaybackCredentials(
      asset.hlsPlaylistObjectKey,
      asset.hlsObjectPrefix,
    );
  }

  async viewers(ownerId: string, storyId: string) {
    const story = await this.prisma.story.findFirst({
      where: { id: storyId, userId: ownerId, expiresAt: { gt: new Date() } },
      select: { id: true },
    });
    if (!story) throw new NotFoundException('Story not found or you are not its owner');

    const [views, totalCount] = await Promise.all([
      this.prisma.storyView.findMany({
        where: {
          storyId,
          viewer: { status: 'ACTIVE', deletedAt: null },
        },
        orderBy: { viewedAt: 'desc' },
        take: 100,
        include: {
          viewer: {
            select: {
              id: true,
              profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
            },
          },
        },
      }),
      this.prisma.storyView.count({
        where: { storyId, viewer: { status: 'ACTIVE', deletedAt: null } },
      }),
    ]);
    const blocked = await this.prisma.block.findMany({
      where: {
        OR: [
          { blockerId: ownerId, blockedId: { in: views.map((view) => view.viewer.id) } },
          { blockedId: ownerId, blockerId: { in: views.map((view) => view.viewer.id) } },
        ],
      },
      select: { blockerId: true, blockedId: true },
    });
    const blockedIds = new Set(blocked.flatMap((item) => [item.blockerId, item.blockedId]).filter((id) => id !== ownerId));
    const visible = views.filter((view) => !blockedIds.has(view.viewer.id));
    const blockedViewCount = blockedIds.size
      ? await this.prisma.storyView.count({
          where: {
            storyId,
            viewerId: { in: [...blockedIds] },
            viewer: { status: 'ACTIVE', deletedAt: null },
          },
        })
      : 0;
    const viewers = await Promise.all(visible.map(async (view) => ({
      userId: view.viewer.id,
      displayName: view.viewer.profile?.displayName ?? 'WINNA user',
      username: view.viewer.profile?.username ?? '',
      avatarUrl: view.viewer.profile?.avatarObjectKey
        ? await this.media.createProfileImageDeliveryUrl(
            view.viewer.id,
            view.viewer.profile.avatarObjectKey,
            MediaPurpose.AVATAR,
          )
        : null,
      viewedAt: view.viewedAt,
    })));
    return { storyId, totalViews: Math.max(0, totalCount - blockedViewCount), viewers };
  }

  async markViewed(viewerId: string, storyId: string) {
    const story = await this.prisma.story.findFirst({
      where: { id: storyId, expiresAt: { gt: new Date() }, user: { status: 'ACTIVE', deletedAt: null } },
      select: { id: true, userId: true },
    });
    if (!story) throw new NotFoundException('Story not found or expired');
    if (story.userId === viewerId) return { storyId, viewed: false, owner: true };
    if (story.userId !== viewerId) {
      const [follow, block] = await Promise.all([
        this.prisma.followRequest.findFirst({
          where: { senderId: viewerId, recipientId: story.userId, status: FollowRequestStatus.ACCEPTED },
          select: { id: true },
        }),
        this.prisma.block.findFirst({
          where: {
            OR: [
              { blockerId: viewerId, blockedId: story.userId },
              { blockerId: story.userId, blockedId: viewerId },
            ],
          },
          select: { id: true },
        }),
      ]);
      if (!follow || block) throw new ForbiddenException('You cannot view this Story');
    }
    await this.prisma.storyView.upsert({
      where: { storyId_viewerId: { storyId, viewerId } },
      create: { storyId, viewerId },
      update: { viewedAt: new Date() },
    });
    return { storyId, viewed: true };
  }

  async remove(userId: string, storyId: string) {
    const story = await this.prisma.story.findUnique({
      where: { id: storyId },
      select: { id: true, userId: true, expiresAt: true },
    });
    if (!story || story.expiresAt <= new Date()) throw new NotFoundException('Story not found or expired');
    if (story.userId !== userId) throw new ForbiddenException('You can only delete your own story');
    await this.prisma.story.delete({ where: { id: storyId } });
    return { id: storyId, deleted: true };
  }
}
