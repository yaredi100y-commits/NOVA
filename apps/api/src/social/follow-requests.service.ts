import { ConflictException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { FollowRequestStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class FollowRequestsService {
  constructor(private readonly prisma: PrismaService) {}

  async create(senderId: string, recipientId: string) {
    if (senderId === recipientId) throw new ConflictException('You cannot follow your own profile');
    const recipient = await this.prisma.user.findFirst({
      where: { id: recipientId, status: 'ACTIVE', deletedAt: null },
      select: { id: true, profile: { select: { isPrivate: true } } },
    });
    if (!recipient?.profile) throw new NotFoundException('Profile not found');

    const existing = await this.prisma.followRequest.findUnique({
      where: { senderId_recipientId: { senderId, recipientId } },
    });
    if (existing?.status === FollowRequestStatus.PENDING) throw new ConflictException('A follow request is already pending');
    if (existing?.status === FollowRequestStatus.ACCEPTED) throw new ConflictException('You already follow this profile');
    if (existing) {
      return this.prisma.followRequest.update({
        where: { id: existing.id },
        data: { status: recipient.profile.isPrivate ? FollowRequestStatus.PENDING : FollowRequestStatus.ACCEPTED, respondedAt: recipient.profile.isPrivate ? null : new Date() },
        select: { id: true, status: true, createdAt: true },
      });
    }
    return this.prisma.followRequest.create({
      data: { senderId, recipientId, status: recipient.profile.isPrivate ? FollowRequestStatus.PENDING : FollowRequestStatus.ACCEPTED, respondedAt: recipient.profile.isPrivate ? undefined : new Date() },
      select: { id: true, status: true, createdAt: true },
    });
  }

  inbox(userId: string) {
    return this.prisma.followRequest.findMany({
      where: { recipientId: userId, status: FollowRequestStatus.PENDING },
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
    return this.prisma.followRequest.findUnique({
      where: { id: requestId },
      select: { id: true, status: true, respondedAt: true },
    });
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
    return this.prisma.followRequest.findMany({
      where: { recipientId: ownerId, status: FollowRequestStatus.ACCEPTED },
      orderBy: { respondedAt: 'desc' }, take: 50,
      select: { sender: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } }, respondedAt: true },
    });
  }

  async listFollowing(viewerId: string, ownerId: string) {
    if (!(await this.canViewPrivateProfile(viewerId, ownerId))) {
      throw new ForbiddenException('Approval is required to view this private profile');
    }
    return this.prisma.followRequest.findMany({
      where: { senderId: ownerId, status: FollowRequestStatus.ACCEPTED },
      orderBy: { respondedAt: 'desc' }, take: 50,
      select: { recipient: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } }, respondedAt: true },
    });
  }

  async canViewPrivateProfile(viewerId: string | null, ownerId: string) {
    if (viewerId === ownerId) return true;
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