import {
  BadRequestException, ForbiddenException, Injectable, NotFoundException,
} from '@nestjs/common';
import { ConversationType, MediaAssetStatus, MediaPurpose, MessageAttachmentKind } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { MediaStorageService } from '../media/media-storage.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class MessagingService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaStorageService,
    private readonly notifications: NotificationsService,
  ) {}

  private async assertNotBlocked(userA: string, userB: string) {
    const block = await this.prisma.block.findFirst({
      where: { OR: [{ blockerId: userA, blockedId: userB }, { blockerId: userB, blockedId: userA }] },
      select: { id: true },
    });
    if (block) throw new ForbiddenException('Messaging is unavailable for one of these users.');
  }


  async heartbeat(userId: string) {
    const presence = await this.prisma.userPresence.upsert({
      where: { userId },
      create: { userId, lastSeenAt: new Date() },
      update: { lastSeenAt: new Date() },
      select: { lastSeenAt: true },
    });
    return { lastSeenAt: presence.lastSeenAt };
  }

  async setTyping(userId: string, conversationId: string, isTyping: boolean) {
    await this.assertParticipant(userId, conversationId);
    if (!isTyping) {
      await this.prisma.typingIndicator.deleteMany({ where: { conversationId, userId } });
      return { typing: false };
    }
    const expiresAt = new Date(Date.now() + 6000);
    await this.prisma.typingIndicator.upsert({
      where: { conversationId_userId: { conversationId, userId } },
      create: { conversationId, userId, expiresAt },
      update: { expiresAt },
    });
    return { typing: true, expiresAt };
  }

  async getConversationPresence(userId: string, conversationId: string) {
    await this.assertParticipant(userId, conversationId);
    const members = await this.prisma.conversationParticipant.findMany({
      where: { conversationId, userId: { not: userId } },
      select: {
        userId: true,
        user: { select: { profile: { select: { displayName: true, username: true } }, presence: { select: { lastSeenAt: true } } } },
      },
    });
    const now = Date.now();
    const typing = await this.prisma.typingIndicator.findMany({
      where: { conversationId, userId: { not: userId }, expiresAt: { gt: new Date(now) } },
      select: { userId: true, user: { select: { profile: { select: { displayName: true, username: true } } } } },
    });
    return {
      members: members.map((member) => {
        const lastSeenAt = member.user.presence?.lastSeenAt ?? null;
        return {
          userId: member.userId,
          displayName: member.user.profile?.displayName ?? member.user.profile?.username ?? 'WINNA user',
          username: member.user.profile?.username ?? '',
          online: !!lastSeenAt && now - lastSeenAt.getTime() < 45000,
          lastSeenAt,
        };
      }),
      typing: typing.map((item) => ({
        userId: item.userId,
        displayName: item.user.profile?.displayName ?? item.user.profile?.username ?? 'Someone',
      })),
    };
  }

  async startConversation(userId: string, username: string) {
    const normalized = username.trim().replace(/^@/, '').toLowerCase();
    const target = await this.prisma.profile.findFirst({
      where: { usernameNormalized: normalized, user: { status: 'ACTIVE', deletedAt: null } },
      select: { userId: true },
    });
    if (!target) throw new NotFoundException('User not found.');
    if (target.userId === userId) throw new BadRequestException('You cannot message yourself.');
    await this.assertNotBlocked(userId, target.userId);
    const [first, second] = [userId, target.userId].sort();
    const conversation = await this.prisma.conversation.upsert({
      where: { directKey: `${first}:${second}` },
      create: {
        type: ConversationType.DIRECT,
        directKey: `${first}:${second}`,
        participants: { create: [{ userId }, { userId: target.userId }] },
      },
      update: {},
      select: { id: true },
    });
    return { conversationId: conversation.id };
  }

  async createGroupConversation(userId: string, title: string, usernames: string[]) {
    const normalized = [...new Set(usernames.map((name) => name.trim().replace(/^@/, '').toLowerCase()))];
    if (normalized.length < 2) throw new BadRequestException('A group needs at least two other members.');
    if (title.trim().length < 2) throw new BadRequestException('Group name must contain at least 2 characters.');
    const profiles = await this.prisma.profile.findMany({
      where: {
        usernameNormalized: { in: normalized },
        user: { status: 'ACTIVE', deletedAt: null },
      },
      select: { userId: true, usernameNormalized: true },
    });
    if (profiles.length !== normalized.length) throw new NotFoundException('One or more group members could not be found.');
    for (const profile of profiles) await this.assertNotBlocked(userId, profile.userId);
    const conversation = await this.prisma.conversation.create({
      data: {
        type: ConversationType.GROUP,
        title: title.trim(),
        participants: { create: [{ userId }, ...profiles.map((profile) => ({ userId: profile.userId }))] },
      },
      select: { id: true },
    });
    return { conversationId: conversation.id };
  }

  async listConversations(userId: string) {
    const rows = await this.prisma.conversation.findMany({
      where: { participants: { some: { userId } } },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true, type: true, title: true, updatedAt: true,
        participants: {
          select: {
            userId: true, lastReadAt: true,
            user: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
          },
        },
        messages: {
          where: { deletedAt: null }, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: 1,
          select: { id: true, senderId: true, body: true, createdAt: true },
        },
      },
    });
    return Promise.all(rows.map(async (row) => {
      const me = row.participants.find((p) => p.userId === userId);
      const others = row.participants.filter((p) => p.userId !== userId);
      const unreadCount = await this.prisma.directMessage.count({
        where: {
          conversationId: row.id,
          senderId: { not: userId },
          deletedAt: null,
          createdAt: { gt: me?.lastReadAt ?? new Date(0) },
        },
      });
      return {
        id: row.id,
        type: row.type,
        title: row.type === ConversationType.GROUP ? row.title : null,
        updatedAt: row.updatedAt,
        otherParticipant: row.type === ConversationType.DIRECT ? others[0] ?? null : null,
        members: row.type === ConversationType.GROUP ? others.map((p) => ({
          userId: p.userId, profile: p.user.profile,
        })) : [],
        memberCount: row.participants.length,
        lastMessage: row.messages[0] ?? null,
        unreadCount,
      };
    }));
  }

  private async assertParticipant(userId: string, conversationId: string) {
    const participant = await this.prisma.conversationParticipant.findUnique({
      where: { conversationId_userId: { conversationId, userId } },
      select: { id: true },
    });
    if (!participant) throw new NotFoundException('Conversation not found.');
  }

  private async withAttachmentUrls<T extends { attachments?: Array<{ id: string; assetId: string; kind: MessageAttachmentKind; fileName: string; mimeType: string; sizeBytes: bigint }> }>(message: T) {
    const attachments = await Promise.all((message.attachments ?? []).map(async (item) => ({
      id: item.id,
      assetId: item.assetId,
      kind: item.kind,
      fileName: item.fileName,
      mimeType: item.mimeType,
      sizeBytes: item.sizeBytes.toString(),
      downloadUrl: await this.media.createMessageAttachmentDownloadUrl(item.assetId),
    })));
    return { ...message, attachments };
  }

  async listMessages(userId: string, conversationId: string) {
    await this.assertParticipant(userId, conversationId);
    // Fetching a message in the recipient's Inbox is the server-confirmed delivery event.
    await this.prisma.messageReceipt.updateMany({
      where: { recipientId: userId, deliveredAt: null, message: { conversationId, senderId: { not: userId } } },
      data: { deliveredAt: new Date() },
    });
    const [messages] = await Promise.all([
      this.prisma.directMessage.findMany({
        where: { conversationId, deletedAt: null },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 100,
        select: {
          id: true, senderId: true, body: true, createdAt: true, editedAt: true,
          sender: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
          attachments: { select: { id: true, assetId: true, kind: true, fileName: true, mimeType: true, sizeBytes: true } },
          receipts: { select: { recipientId: true, deliveredAt: true, readAt: true } },
        },
      }),
      this.markRead(userId, conversationId),
    ]);
    return Promise.all(messages.reverse().map(async (message) => ({
      ...await this.withAttachmentUrls(message),
      isMine: message.senderId === userId,
      receiptSummary: message.senderId === userId ? {
        total: message.receipts.length,
        delivered: message.receipts.filter((receipt) => receipt.deliveredAt !== null).length,
        read: message.receipts.filter((receipt) => receipt.readAt !== null).length,
      } : null,
    })));
  }

  async sendMessage(userId: string, conversationId: string, body?: string, attachmentAssetIds: string[] = []) {
    const text = body?.trim() ?? '';
    const ids = [...new Set(attachmentAssetIds)];
    if (!text && ids.length === 0) throw new BadRequestException('A message must contain text or an attachment.');
    if (text.length > 4000) throw new BadRequestException('Message text is too long.');
    const conversation = await this.prisma.conversation.findFirst({
      where: { id: conversationId, participants: { some: { userId } } },
      select: { type: true, participants: { select: { userId: true } } },
    });
    if (!conversation) throw new NotFoundException('Conversation not found.');
    for (const participant of conversation.participants) {
      if (participant.userId !== userId) await this.assertNotBlocked(userId, participant.userId);
    }

    const assets = ids.length ? await this.prisma.mediaAsset.findMany({
      where: { id: { in: ids }, ownerId: userId, purpose: MediaPurpose.CONTENT, status: MediaAssetStatus.READY },
      select: { id: true, mimeType: true, processedMimeType: true, originalFilename: true, sizeBytes: true },
    }) : [];
    if (assets.length !== ids.length) throw new BadRequestException('Every attachment must be uploaded by you and finish security processing first.');

    const message = await this.prisma.directMessage.create({
      data: {
        receipts: {
          create: conversation.participants
            .filter((participant) => participant.userId !== userId)
            .map((participant) => ({ recipientId: participant.userId })),
        },
        conversationId, senderId: userId, body: text,
        attachments: {
          create: assets.map((asset) => {
            const mime = asset.processedMimeType ?? asset.mimeType;
            const kind = mime.startsWith('image/') ? MessageAttachmentKind.IMAGE
              : mime.startsWith('video/') ? MessageAttachmentKind.VIDEO
              : mime.startsWith('audio/') ? MessageAttachmentKind.AUDIO
              : MessageAttachmentKind.DOCUMENT;
            return {
              assetId: asset.id, kind, fileName: asset.originalFilename ?? 'Attachment',
              mimeType: mime, sizeBytes: asset.sizeBytes,
            };
          }),
        },
      },
      select: {
        id: true, senderId: true, body: true, createdAt: true,
        attachments: { select: { id: true, assetId: true, kind: true, fileName: true, mimeType: true, sizeBytes: true } },
        receipts: { select: { recipientId: true, deliveredAt: true, readAt: true } },
      },
    });
    await this.prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
    await Promise.all(conversation.participants
      .filter((participant) => participant.userId !== userId)
      .map((participant) => this.notifications.create({
        recipientId: participant.userId,
        actorId: userId,
        type: 'SYSTEM',
        title: 'New WINNA message',
        body: text ? text.slice(0, 120) : 'You received a media attachment.',
        resourceType: 'MESSAGE',
        resourceId: conversationId,
      })));
    return this.withAttachmentUrls(message);
  }

  async markRead(userId: string, conversationId: string) {
    const readAt = new Date();
    await this.prisma.messageReceipt.updateMany({
      where: { recipientId: userId, readAt: null, message: { conversationId, senderId: { not: userId } } },
      data: { deliveredAt: readAt, readAt },
    });
    const result = await this.prisma.conversationParticipant.updateMany({
      where: { conversationId, userId }, data: { lastReadAt: new Date() },
    });
    if (result.count === 0) throw new NotFoundException('Conversation not found.');
    return { success: true };
  }
}
