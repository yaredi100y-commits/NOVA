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
      const originalDay = result.getUTCDate();
      const targetMonth = result.getUTCMonth() + 3;
      result.setUTCDate(1);
      result.setUTCMonth(targetMonth);
      const lastDay = new Date(Date.UTC(result.getUTCFullYear(), result.getUTCMonth() + 1, 0)).getUTCDate();
      result.setUTCDate(Math.min(originalDay, lastDay));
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
    mediaAsset: { processedObjectKey: string | null; thumbnailObjectKey: string | null };
    user: { profile: { displayName: string; username: string; avatarObjectKey: string | null } | null };
  }) {
    if (!story.mediaAsset.processedObjectKey) throw new NotFoundException('Story media is unavailable');
    const delivery = await this.media.createContentDeliveryUrls(
      story.userId,
      story.mediaAsset.processedObjectKey,
      story.mediaAsset.thumbnailObjectKey,
    );
    return {
      id: story.id,
      userId: story.userId,
      caption: story.caption,
      expiry: story.expiry,
      publishedAt: story.publishedAt,
      expiresAt: story.expiresAt,
      remainingMilliseconds: Math.max(0, story.expiresAt.getTime() - Date.now()),
      mediaUrl: delivery.mediaUrl,
      thumbnailUrl: delivery.thumbnailUrl,
      mimeType: delivery.mimeType,
      profile: story.user.profile
        ? {
            displayName: story.user.profile.displayName,
            username: story.user.profile.username,
            avatarObjectKey: story.user.profile.avatarObjectKey,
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
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true } },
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
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true } },
        user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    return Promise.all(stories.map((story) => this.present(story)));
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
        mediaAsset: { select: { processedObjectKey: true, thumbnailObjectKey: true } },
        user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    return Promise.all(stories.map((story) => this.present(story)));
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
