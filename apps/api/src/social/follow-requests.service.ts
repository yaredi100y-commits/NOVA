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
    if (!recipient.profile.isPrivate) throw new ConflictException('This profile is public; public follow is not implemented yet');
    const existing = await this.prisma.followRequest.findUnique({
      where: { senderId_recipientId: { senderId, recipientId } },
    });
    if (existing?.status === FollowRequestStatus.PENDING) throw new ConflictException('A follow request is already pending');
    if (existing?.status === FollowRequestStatus.ACCEPTED) throw new ConflictException('You already follow this profile');
    if (existing) {
      return this.prisma.followRequest.update({
        where: { id: existing.id },
        data: { status: FollowRequestStatus.PENDING, respondedAt: null },
        select: { id: true, status: true, createdAt: true },
      });
    }
    return this.prisma.followRequest.create({
      data: { senderId, recipientId },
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
    return this.prisma.followRequest.update({
      where: { id: requestId },
      data: { status: accept ? FollowRequestStatus.ACCEPTED : FollowRequestStatus.DECLINED, respondedAt: new Date() },
      select: { id: true, status: true, respondedAt: true },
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