import { Injectable, NotFoundException } from '@nestjs/common';
import { NotificationType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

type CreateNotificationInput = {
  recipientId: string;
  actorId?: string | null;
  type: NotificationType;
  title: string;
  body: string;
  resourceType?: string;
  resourceId?: string;
};

@Injectable()
export class NotificationsService {
  constructor(private readonly prisma: PrismaService) {}

  create(input: CreateNotificationInput) {
    if (input.actorId && input.actorId === input.recipientId) return null;
    return this.prisma.notification.create({
      data: {
        recipientId: input.recipientId,
        actorId: input.actorId ?? null,
        type: input.type,
        title: input.title,
        body: input.body,
        resourceType: input.resourceType,
        resourceId: input.resourceId,
      },
      select: { id: true, type: true, createdAt: true },
    });
  }

  async list(userId: string) {
    const [blockedByMe, blockedMe] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: userId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: userId }, select: { blockerId: true } }),
    ]);
    const blockedActorIds = [
      ...new Set([
        ...blockedByMe.map((item) => item.blockedId),
        ...blockedMe.map((item) => item.blockerId),
      ]),
    ];
    return this.prisma.notification.findMany({
      where: {
        recipientId: userId,
        OR: [{ actorId: null }, { actorId: { notIn: blockedActorIds } }],
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true,
        type: true,
        title: true,
        body: true,
        resourceType: true,
        resourceId: true,
        readAt: true,
        createdAt: true,
        actor: {
          select: {
            id: true,
            profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
          },
        },
      },
    });
  }

  async unreadCount(userId: string) {
    const [blockedByMe, blockedMe] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: userId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: userId }, select: { blockerId: true } }),
    ]);
    const blockedActorIds = [
      ...new Set([
        ...blockedByMe.map((item) => item.blockedId),
        ...blockedMe.map((item) => item.blockerId),
      ]),
    ];
    const count = await this.prisma.notification.count({
      where: {
        recipientId: userId,
        readAt: null,
        OR: [{ actorId: null }, { actorId: { notIn: blockedActorIds } }],
      },
    });
    return { unreadCount: count };
  }

  async markRead(userId: string, notificationId: string) {
    const result = await this.prisma.notification.updateMany({
      where: { id: notificationId, recipientId: userId, readAt: null },
      data: { readAt: new Date() },
    });
    if (result.count === 1) {
      return this.prisma.notification.findFirst({
        where: { id: notificationId, recipientId: userId },
        select: { id: true, readAt: true },
      });
    }
    const existing = await this.prisma.notification.findFirst({
      where: { id: notificationId, recipientId: userId },
      select: { id: true, readAt: true },
    });
    if (!existing) throw new NotFoundException('Notification not found');
    return existing;
  }

  async markAllRead(userId: string) {
    const result = await this.prisma.notification.updateMany({
      where: { recipientId: userId, readAt: null },
      data: { readAt: new Date() },
    });
    return { updatedCount: result.count };
  }
}