import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { ForbiddenException } from '@nestjs/common';
import { FollowRequestsService } from '../social/follow-requests.service';

@Injectable()
export class ProfileService {
  constructor(private readonly prisma: PrismaService) {}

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
        createdAt: true,
        updatedAt: true,
      },
    });
    if (!profile) throw new NotFoundException('Profile not found');
    return profile;
  }

  async getVisibleProfile(username: string, viewerId: string, access: FollowRequestsService) {
    const profile = await this.prisma.profile.findFirst({
      where: { usernameNormalized: username.toLowerCase(), user: { status: 'ACTIVE', deletedAt: null } },
      select: {
        id: true, userId: true, accountType: true, displayName: true, username: true,
        bio: true, avatarObjectKey: true, coverObjectKey: true, preferredLanguage: true,
        isPrivate: true, createdAt: true,
      },
    });
    if (!profile) throw new NotFoundException('Profile not found');
    if (!(await access.canViewPrivateProfile(viewerId, profile.userId))) {
      throw new ForbiddenException('Follow request approval is required to view this private profile');
    }
    return profile;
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

    return this.prisma.profile.update({
      where: { userId },
      data,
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
        createdAt: true,
        updatedAt: true,
      },
    });
  }
}
