import { ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { MediaPurpose } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { FollowRequestsService } from '../social/follow-requests.service';
import { MediaStorageService } from '../media/media-storage.service';

@Injectable()
export class ProfileService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaStorageService,
  ) {}

  private async presentProfile<T extends {
    userId: string;
    avatarObjectKey: string | null;
    coverObjectKey: string | null;
  }>(profile: T) {
    const { avatarObjectKey, coverObjectKey, ...safeProfile } = profile;
    const [avatarUrl, coverUrl] = await Promise.all([
      avatarObjectKey
        ? this.media.createProfileImageDeliveryUrl(profile.userId, avatarObjectKey, MediaPurpose.AVATAR)
        : Promise.resolve(null),
      coverObjectKey
        ? this.media.createProfileImageDeliveryUrl(profile.userId, coverObjectKey, MediaPurpose.COVER)
        : Promise.resolve(null),
    ]);
    return { ...safeProfile, avatarUrl, coverUrl };
  }

  async getMyProfile(userId: string) {
    const profile = await this.prisma.profile.findUnique({
      where: { userId },
      select: {
        id: true,
        userId: true,
        accountType: true,
        displayName: true,
        username: true,
        bio: true,
        avatarObjectKey: true,
        coverObjectKey: true,
        preferredLanguage: true,
        isPrivate: true,
        isAgeRestricted: true,
        createdAt: true,
        updatedAt: true,
      },
    });
    if (!profile) throw new NotFoundException('Profile not found');
    return this.presentProfile(profile);
  }

  async getMyStats(userId: string) {
    const [posts, clips, followers, following, likes] = await Promise.all([
      this.prisma.contentItem.count({
        where: { authorId: userId, status: 'PUBLISHED', type: { in: ['POST', 'ARTICLE'] } },
      }),
      this.prisma.contentItem.count({
        where: { authorId: userId, status: 'PUBLISHED', type: 'VIDEO' },
      }),
      this.prisma.followRequest.count({
        where: { recipientId: userId, status: 'ACCEPTED' },
      }),
      this.prisma.followRequest.count({
        where: { senderId: userId, status: 'ACCEPTED' },
      }),
      this.prisma.contentReaction.count({
        where: { content: { authorId: userId }, type: 'LIKE' },
      }),
    ]);
    return { posts, clips, followers, following, likes };
  }

  async getVisibleProfile(username: string, viewerId: string, access: FollowRequestsService) {
    const profile = await this.prisma.profile.findFirst({
      where: { usernameNormalized: username.toLowerCase(), user: { status: 'ACTIVE', deletedAt: null } },
      select: {
        id: true, userId: true, accountType: true, displayName: true, username: true,
        bio: true, avatarObjectKey: true, coverObjectKey: true, preferredLanguage: true,
        isPrivate: true,
        isAgeRestricted: true, createdAt: true,
        user: { select: { presence: { select: { lastSeenAt: true } } } },
      },
    });
    if (!profile) throw new NotFoundException('Profile not found');
    const canViewContent = await access.canViewPrivateProfile(viewerId, profile.userId);
    const { user, ...safeProfile } = profile;
    const presented = await this.presentProfile(safeProfile);
    const lastSeenAt = user.presence?.lastSeenAt ?? null;
    const isOnline = !!lastSeenAt && Date.now() - lastSeenAt.getTime() < 90000;
    return { ...presented, isOnline, canViewContent };
  }

  async getVisibleStats(username: string, viewerId: string, access: FollowRequestsService) {
    const profile = await this.prisma.profile.findFirst({
      where: { usernameNormalized: username.toLowerCase(), user: { status: 'ACTIVE', deletedAt: null } },
      select: { userId: true },
    });
    if (!profile) throw new NotFoundException('Profile not found');
    if (!(await access.canViewPrivateProfile(viewerId, profile.userId))) {
      throw new ForbiddenException('Approval is required to view profile statistics');
    }
    const userId = profile.userId;
    const [posts, clips, followers, following, likes] = await Promise.all([
      this.prisma.contentItem.count({
        where: { authorId: userId, status: 'PUBLISHED', type: { in: ['POST', 'ARTICLE'] } },
      }),
      this.prisma.contentItem.count({
        where: { authorId: userId, status: 'PUBLISHED', type: 'VIDEO' },
      }),
      this.prisma.followRequest.count({
        where: { recipientId: userId, status: 'ACCEPTED' },
      }),
      this.prisma.followRequest.count({
        where: { senderId: userId, status: 'ACCEPTED' },
      }),
      this.prisma.contentReaction.count({
        where: { content: { authorId: userId }, type: 'LIKE' },
      }),
    ]);
    return { posts, clips, followers, following, likes };
  }

  async updateMyProfile(userId: string, dto: UpdateProfileDto) {
    const existing = await this.prisma.profile.findUnique({
      where: { userId },
      select: { id: true },
    });
    if (!existing) throw new NotFoundException('Profile not found');

    const data: Record<string, unknown> = { ...dto };
    if (dto.username !== undefined) {
      const normalized = dto.username.toLowerCase();
      const collision = await this.prisma.profile.findFirst({
        where: { usernameNormalized: normalized, NOT: { userId } },
        select: { id: true },
      });
      if (collision) throw new ConflictException('Username is already taken');
      data.username = dto.username;
      data.usernameNormalized = normalized;
    }

    const updated = await this.prisma.profile.update({
      where: { userId },
      data,
      select: {
        id: true, userId: true, accountType: true, displayName: true, username: true,
        bio: true, avatarObjectKey: true, coverObjectKey: true, preferredLanguage: true,
        isPrivate: true,
        isAgeRestricted: true, createdAt: true, updatedAt: true,
      },
    });
    return this.presentProfile(updated);
  }

  async setProfileImage(userId: string, purpose: MediaPurpose, assetId: string) {
    if (purpose !== MediaPurpose.AVATAR && purpose !== MediaPurpose.COVER) {
      throw new ForbiddenException('Unsupported profile image purpose');
    }
    const processedObjectKey = await this.media.getReadyProfileImageAsset(userId, assetId, purpose);
    const imageData = purpose === MediaPurpose.AVATAR
      ? { avatarObjectKey: processedObjectKey }
      : { coverObjectKey: processedObjectKey };
    const updated = await this.prisma.profile.update({
      where: { userId },
      data: imageData,
      select: {
        id: true, userId: true, accountType: true, displayName: true, username: true,
        bio: true, avatarObjectKey: true, coverObjectKey: true, preferredLanguage: true,
        isPrivate: true,
        isAgeRestricted: true, createdAt: true, updatedAt: true,
      },
    });
    return this.presentProfile(updated);
  }

  async clearProfileImage(userId: string, purpose: MediaPurpose) {
    if (purpose !== MediaPurpose.AVATAR && purpose !== MediaPurpose.COVER) {
      throw new ForbiddenException('Unsupported profile image purpose');
    }
    const imageData = purpose === MediaPurpose.AVATAR
      ? { avatarObjectKey: null }
      : { coverObjectKey: null };
    const updated = await this.prisma.profile.update({
      where: { userId },
      data: imageData,
      select: {
        id: true, userId: true, accountType: true, displayName: true, username: true,
        bio: true, avatarObjectKey: true, coverObjectKey: true, preferredLanguage: true,
        isPrivate: true,
        isAgeRestricted: true, createdAt: true, updatedAt: true,
      },
    });
    return this.presentProfile(updated);
  }
}
