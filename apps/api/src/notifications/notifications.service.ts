import { Injectable, Logger, MessageEvent, NotFoundException } from '@nestjs/common';
import { NotificationType } from '@prisma/client';
import { Observable, Subject, interval } from 'rxjs';
import { PrismaService } from '../prisma/prisma.service';
import { FcmService } from './fcm.service';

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
  private readonly logger = new Logger(NotificationsService.name);
  private readonly streams = new Map<string, Set<Subject<MessageEvent>>>();

  constructor(
    private readonly prisma: PrismaService,
    private readonly fcm: FcmService,
  ) {}

  async create(input: CreateNotificationInput) {
    if (input.actorId && input.actorId === input.recipientId) return null;
    if (input.actorId) {
      const muted = await this.prisma.mute.findUnique({
        where: { muterId_mutedId: { muterId: input.recipientId, mutedId: input.actorId } },
        select: { id: true },
      });
      if (muted) return null;
    }
    try {
      const notification = await this.prisma.notification.create({
        data: {
          recipientId: input.recipientId,
          actorId: input.actorId ?? null,
          type: input.type,
          title: input.title,
          body: input.body,
          resourceType: input.resourceType,
          resourceId: input.resourceId,
        },
        select: { id: true, type: true, title: true, body: true, resourceType: true, resourceId: true, createdAt: true },
      });
      this.publish(input.recipientId, { type: 'notification', data: notification });
      const preferences = await this.prisma.notificationPreference.findUnique({
        where: { userId: input.recipientId },
        select: { pushSocial: true, pushMessages: true, pushSystem: true },
      });
      const isCriticalSecurity = input.resourceType === 'SECURITY';
      const pushEnabled = isCriticalSecurity ||
        (input.resourceType === 'MESSAGE'
          ? (preferences?.pushMessages ?? true)
          : input.type === 'SYSTEM'
            ? (preferences?.pushSystem ?? true)
            : (preferences?.pushSocial ?? true));
      if (pushEnabled) {
        void this.fcm.sendToUser(input.recipientId, notification).catch(() => undefined);
      }
      return notification;
    } catch {
      this.logger.error('Failed to persist a notification');
      return null;
    }
  }

  async broadcastSystemAnnouncement(input: { title: string; body: string }) {
    const recipients = await this.prisma.user.findMany({
      where: { status: 'ACTIVE', deletedAt: null },
      select: { id: true },
    });
    let deliveredCount = 0;
    for (let offset = 0; offset < recipients.length; offset += 25) {
      const batch = recipients.slice(offset, offset + 25);
      const results = await Promise.all(batch.map((recipient) =>
        this.create({
          recipientId: recipient.id,
          type: 'SYSTEM',
          title: input.title.trim(),
          body: input.body.trim(),
          resourceType: 'SYSTEM_ANNOUNCEMENT',
        }),
      ));
      deliveredCount += results.filter(Boolean).length;
    }
    return { recipientCount: recipients.length, deliveredCount };
  }

  stream(userId: string): Observable<MessageEvent> {
    return new Observable<MessageEvent>((subscriber) => {
      const subject = new Subject<MessageEvent>();
      const userStreams = this.streams.get(userId) ?? new Set<Subject<MessageEvent>>();
      userStreams.add(subject);
      this.streams.set(userId, userStreams);
      subscriber.next({ type: 'connected', data: { connected: true } });
      const liveSubscription = subject.subscribe(subscriber);
      const heartbeatSubscription = interval(25000).subscribe(() => {
        subscriber.next({ type: 'heartbeat', data: { at: new Date().toISOString() } });
      });
      return () => {
        liveSubscription.unsubscribe();
        heartbeatSubscription.unsubscribe();
        subject.complete();
        const current = this.streams.get(userId);
        current?.delete(subject);
        if (current?.size === 0) this.streams.delete(userId);
      };
    });
  }

  async publishPresenceEvent(data: { userId: string; isOnline: boolean; changedAt: Date }) {
    // Presence is relevant to accepted followers, not every connected SSE client.
    // Include the account's own sessions so its other signed-in devices stay in sync.
    const blocked = await this.prisma.block.findMany({
      where: { OR: [{ blockerId: data.userId }, { blockedId: data.userId }] },
      select: { blockerId: true, blockedId: true },
    });
    const blockedIds = [...new Set(blocked.map((item) =>
      item.blockerId === data.userId ? item.blockedId : item.blockerId,
    ))];
    const followers = await this.prisma.followRequest.findMany({
      where: {
        recipientId: data.userId,
        status: 'ACCEPTED',
        senderId: { notIn: blockedIds },
        sender: { status: 'ACTIVE', deletedAt: null },
      },
      select: { senderId: true },
    });
    const recipients = new Set([data.userId, ...followers.map((item) => item.senderId)]);
    const event: MessageEvent = { type: 'presence', data };
    for (const recipientId of recipients) {
      this.publish(recipientId, event);
    }
  }

  publishMessageEvent(userId: string, data: { conversationId: string; messageId: string; senderId: string; createdAt: Date }) {
    this.publish(userId, { type: 'message', data });
  }

  private publish(userId: string, event: MessageEvent) {
    for (const stream of this.streams.get(userId) ?? []) stream.next(event);
  }

  async getPreferences(userId: string) {
    const preferences = await this.prisma.notificationPreference.findUnique({
      where: { userId },
      select: { pushSocial: true, pushMessages: true, pushSystem: true },
    });
    return preferences ?? { pushSocial: true, pushMessages: true, pushSystem: true };
  }

  async updatePreferences(userId: string, input: {
    pushSocial?: boolean;
    pushMessages?: boolean;
    pushSystem?: boolean;
  }) {
    return this.prisma.notificationPreference.upsert({
      where: { userId },
      create: { userId, ...input },
      update: input,
      select: { pushSocial: true, pushMessages: true, pushSystem: true },
    });
  }

  async list(userId: string) {
    const [blockedByMe, blockedMe, mutedActors] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: userId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: userId }, select: { blockerId: true } }),
      this.prisma.mute.findMany({ where: { muterId: userId }, select: { mutedId: true } }),
    ]);
    const blockedActorIds = [...new Set([
      ...blockedByMe.map((item) => item.blockedId),
      ...blockedMe.map((item) => item.blockerId),
      ...mutedActors.map((item) => item.mutedId),
    ])];
    return this.prisma.notification.findMany({
      where: {
        recipientId: userId,
        OR: [{ actorId: null }, { actorId: { notIn: blockedActorIds } }],
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true, type: true, title: true, body: true, resourceType: true,
        resourceId: true, readAt: true, createdAt: true,
        actor: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
  }

  async unreadCount(userId: string) {
    const [blockedByMe, blockedMe, mutedActors] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: userId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: userId }, select: { blockerId: true } }),
      this.prisma.mute.findMany({ where: { muterId: userId }, select: { mutedId: true } }),
    ]);
    const blockedActorIds = [...new Set([
      ...blockedByMe.map((item) => item.blockedId),
      ...blockedMe.map((item) => item.blockerId),
      ...mutedActors.map((item) => item.mutedId),
    ])];
    const count = await this.prisma.notification.count({
      where: {
        recipientId: userId, readAt: null,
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
      const updated = await this.prisma.notification.findFirst({
        where: { id: notificationId, recipientId: userId },
        select: { id: true, readAt: true },
      });
      if (updated) this.publish(userId, { type: 'notification_read', data: updated });
      return updated;
    }
    const existing = await this.prisma.notification.findFirst({
      where: { id: notificationId, recipientId: userId },
      select: { id: true, readAt: true },
    });
    if (!existing) throw new NotFoundException('Notification not found');
    this.publish(userId, { type: 'notification_read', data: existing });
    return existing;
  }

  async markAllRead(userId: string) {
    const result = await this.prisma.notification.updateMany({
      where: { recipientId: userId, readAt: null },
      data: { readAt: new Date() },
    });
    this.publish(userId, { type: 'notifications_read_all', data: { updatedCount: result.count } });
    return { updatedCount: result.count };
  }
}
