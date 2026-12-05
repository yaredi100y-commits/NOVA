import { ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { FollowRequestStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class FollowRequestsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notifications: NotificationsService,
  ) {}

  async create(senderId: string, recipientId: string) {
    if (senderId === recipientId) throw new ConflictException('You cannot follow your own profile');
    const recipient = await this.prisma.user.findFirst({
      where: { id: recipientId, status: 'ACTIVE', deletedAt: null },
      select: { id: true, profile: { select: { isPrivate: true } } },
    });
    if (!recipient?.profile) throw new NotFoundException('Profile not found');
    if (await this.isBlockedEitherWay(senderId, recipientId)) {
      throw new ForbiddenException('This follow action is unavailable');
    }

    const existing = await this.prisma.followRequest.findUnique({
      where: { senderId_recipientId: { senderId, recipientId } },
    });
    if (existing?.status === FollowRequestStatus.PENDING) throw new ConflictException('A follow request is already pending');
    if (existing?.status === FollowRequestStatus.ACCEPTED) throw new ConflictException('You already follow this profile');
    const result = existing
      ? await this.prisma.followRequest.update({
          where: { id: existing.id },
          data: {
            status: recipient.profile.isPrivate ? FollowRequestStatus.PENDING : FollowRequestStatus.ACCEPTED,
            respondedAt: recipient.profile.isPrivate ? null : new Date(),
          },
          select: { id: true, status: true, createdAt: true },
        })
      : await this.prisma.followRequest.create({
          data: {
            senderId,
            recipientId,
            status: recipient.profile.isPrivate ? FollowRequestStatus.PENDING : FollowRequestStatus.ACCEPTED,
            respondedAt: recipient.profile.isPrivate ? undefined : new Date(),
          },
          select: { id: true, status: true, createdAt: true },
        });

    await this.notifications.create({
      recipientId,
      actorId: senderId,
      type: recipient.profile.isPrivate ? 'FOLLOW_REQUEST' : 'FOLLOWED',
      title: recipient.profile.isPrivate ? 'New follow request' : 'New follower',
      body: recipient.profile.isPrivate ? 'Someone requested to follow you.' : 'Someone started following you.',
      resourceType: 'follow_request',
      resourceId: result.id,
    });
    return result;
  }

  async inbox(userId: string) {
    const blockedIds = await this.getBlockedUserIds(userId);
    return this.prisma.followRequest.findMany({
      where: { recipientId: userId, senderId: { notIn: blockedIds }, status: FollowRequestStatus.PENDING },
      orderBy: { createdAt: 'desc' }, take: 50,
      select: {
        id: true, status: true, createdAt: true,
        sender: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
  }

  async respond(userId: string, requestId: string, accept: boolean) {
    const request = await this.prisma.followRequest.findUnique({ where: { id: requestId } });
    if (!request) throw new NotFoundException('Follow request not found');
    if (request.recipientId !== userId) throw new ForbiddenException('You cannot respond to this follow request');
    if (request.status !== FollowRequestStatus.PENDING) throw new ConflictException('This follow request is no longer pending');
    const changed = await this.prisma.followRequest.updateMany({
      where: { id: requestId, recipientId: userId, status: FollowRequestStatus.PENDING },
      data: { status: accept ? FollowRequestStatus.ACCEPTED : FollowRequestStatus.DECLINED, respondedAt: new Date() },
    });
    if (changed.count !== 1) throw new ConflictException('This follow request has already been handled');
    const result = await this.prisma.followRequest.findUnique({
      where: { id: requestId },
      select: { id: true, senderId: true, status: true, respondedAt: true },
    });
    if (accept && result) {
      await this.notifications.create({
        recipientId: result.senderId,
        actorId: userId,
        type: 'FOLLOW_REQUEST_ACCEPTED',
        title: 'Follow request accepted',
        body: 'Your follow request was accepted.',
        resourceType: 'follow_request',
        resourceId: result.id,
      });
    }
    if (!result) throw new NotFoundException('Follow request not found');
    const { senderId: _senderId, ...response } = result;
    return response;
  }


  async followStatus(viewerId: string, targetId: string) {
    if (viewerId === targetId) return { status: 'SELF', isFollowing: false };
    if (await this.isBlockedEitherWay(viewerId, targetId)) {
      return { status: 'UNAVAILABLE', isFollowing: false };
    }
    const relation = await this.prisma.followRequest.findUnique({
      where: { senderId_recipientId: { senderId: viewerId, recipientId: targetId } },
      select: { status: true },
    });
    const status = relation?.status ?? 'NONE';
    return {
      status,
      isFollowing: status === FollowRequestStatus.ACCEPTED,
    };
  }

  async follow(followerId: string, targetId: string) {
    return this.create(followerId, targetId);
  }

  async unfollow(followerId: string, targetId: string) {
    if (followerId === targetId) throw new ConflictException('You cannot unfollow your own profile');
    const relation = await this.prisma.followRequest.findUnique({
      where: { senderId_recipientId: { senderId: followerId, recipientId: targetId } },
    });
    if (!relation || relation.status !== FollowRequestStatus.ACCEPTED) {
      throw new NotFoundException('Follow relationship not found');
    }
    return this.prisma.followRequest.update({
      where: { id: relation.id },
      data: { status: FollowRequestStatus.CANCELED, respondedAt: new Date() },
      select: { id: true, status: true, respondedAt: true },
    });
  }

  async listFollowers(viewerId: string, ownerId: string) {
    if (!(await this.canViewPrivateProfile(viewerId, ownerId))) {
      throw new ForbiddenException('Approval is required to view this private profile');
    }
    const blockedIds = await this.getBlockedUserIds(viewerId);
    return this.prisma.followRequest.findMany({
      where: { recipientId: ownerId, senderId: { notIn: blockedIds }, status: FollowRequestStatus.ACCEPTED },
      orderBy: { respondedAt: 'desc' }, take: 50,
      select: { sender: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } }, respondedAt: true },
    });
  }

  async listFollowing(viewerId: string, ownerId: string) {
    if (!(await this.canViewPrivateProfile(viewerId, ownerId))) {
      throw new ForbiddenException('Approval is required to view this private profile');
    }
    const blockedIds = await this.getBlockedUserIds(viewerId);
    return this.prisma.followRequest.findMany({
      where: { senderId: ownerId, recipientId: { notIn: blockedIds }, status: FollowRequestStatus.ACCEPTED },
      orderBy: { respondedAt: 'desc' }, take: 50,
      select: { recipient: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } }, respondedAt: true },
    });
  }

  async mute(muterId: string, mutedId: string) {
    if (muterId === mutedId) throw new ConflictException('You cannot mute your own profile');
    const target = await this.prisma.user.findFirst({
      where: { id: mutedId, status: 'ACTIVE', deletedAt: null, profile: { isNot: null } },
      select: { id: true },
    });
    if (!target) throw new NotFoundException('Profile not found');
    const record = await this.prisma.mute.upsert({
      where: { muterId_mutedId: { muterId, mutedId } },
      create: { muterId, mutedId },
      update: {},
      select: { id: true, mutedId: true, createdAt: true },
    });
    return { ...record, muted: true };
  }

  async unmute(muterId: string, mutedId: string) {
    const result = await this.prisma.mute.deleteMany({ where: { muterId, mutedId } });
    if (result.count !== 1) throw new NotFoundException('Mute relationship not found');
    return { mutedUserId: mutedId, muted: false };
  }

  async listMutedUsers(muterId: string) {
    return this.prisma.mute.findMany({
      where: { muterId },
      orderBy: { createdAt: 'desc' },
      take: 100,
      select: {
        id: true, createdAt: true,
        muted: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
  }

  async block(blockerId: string, blockedId: string) {
    if (blockerId === blockedId) throw new ConflictException('You cannot block your own profile');
    const target = await this.prisma.user.findFirst({
      where: { id: blockedId, status: 'ACTIVE', deletedAt: null, profile: { isNot: null } },
      select: { id: true },
    });
    if (!target) throw new NotFoundException('Profile not found');

    return this.prisma.$transaction(async (tx) => {
      const existing = await tx.block.findUnique({
        where: { blockerId_blockedId: { blockerId, blockedId } },
      });
      const record = existing ?? await tx.block.create({ data: { blockerId, blockedId } });
      await tx.followRequest.updateMany({
        where: {
          status: { in: [FollowRequestStatus.PENDING, FollowRequestStatus.ACCEPTED] },
          OR: [
            { senderId: blockerId, recipientId: blockedId },
            { senderId: blockedId, recipientId: blockerId },
          ],
        },
        data: { status: FollowRequestStatus.CANCELED, respondedAt: new Date() },
      });
      return { id: record.id, blockedUserId: blockedId, createdAt: record.createdAt };
    });
  }

  async unblock(blockerId: string, blockedId: string) {
    const result = await this.prisma.block.deleteMany({ where: { blockerId, blockedId } });
    if (result.count !== 1) throw new NotFoundException('Block relationship not found');
    return { blockedUserId: blockedId, unblocked: true };
  }

  listBlockedUsers(blockerId: string) {
    return this.prisma.block.findMany({
      where: { blockerId },
      orderBy: { createdAt: 'desc' },
      take: 100,
      select: {
        id: true,
        createdAt: true,
        blocked: {
          select: {
            id: true,
            profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
          },
        },
      },
    });
  }

  private async getBlockedUserIds(userId: string): Promise<string[]> {
    const [made, received] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: userId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: userId }, select: { blockerId: true } }),
    ]);
    return [...new Set([...made.map((item) => item.blockedId), ...received.map((item) => item.blockerId)])];
  }

  private async isBlockedEitherWay(firstUserId: string, secondUserId: string) {
    const block = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: firstUserId, blockedId: secondUserId },
          { blockerId: secondUserId, blockedId: firstUserId },
        ],
      },
      select: { id: true },
    });
    return Boolean(block);
  }

  async canViewPrivateProfile(viewerId: string | null, ownerId: string) {
    if (viewerId === ownerId) return true;
    if (viewerId && await this.isBlockedEitherWay(viewerId, ownerId)) return false;
    const owner = await this.prisma.profile.findUnique({ where: { userId: ownerId }, select: { isPrivate: true } });
    if (!owner) return false;
    if (!owner.isPrivate) return true;
    if (!viewerId) return false;
    const accepted = await this.prisma.followRequest.findFirst({
      where: { senderId: viewerId, recipientId: ownerId, status: FollowRequestStatus.ACCEPTED },
      select: { id: true },
    });
    return Boolean(accepted);
  }
}