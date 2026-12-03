import {
  BadRequestException, ForbiddenException, Injectable, NotFoundException,
  OnModuleDestroy, OnModuleInit,
} from '@nestjs/common';
import { ConversationRole, ConversationType, MediaAssetStatus, MediaPurpose, MessageAttachmentKind } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { MediaStorageService } from '../media/media-storage.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class MessagingService implements OnModuleInit, OnModuleDestroy {
  private presenceExpiryTimer?: ReturnType<typeof setInterval>;

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaStorageService,
    private readonly notifications: NotificationsService,
  ) {}

  onModuleInit() {
    this.presenceExpiryTimer = setInterval(() => {
      void this.expireStalePresence().catch((error) => {
        console.error('Presence expiry sweep failed:', error);
      });
    }, 30000);
    this.presenceExpiryTimer.unref?.();
  }

  onModuleDestroy() {
    if (this.presenceExpiryTimer) clearInterval(this.presenceExpiryTimer);
  }

  private async expireStalePresence() {
    const cutoff = new Date(Date.now() - 90000);
    const stale = await this.prisma.userPresence.findMany({
      where: { isOnline: true, lastSeenAt: { lte: cutoff } },
      select: { userId: true, lastSeenAt: true },
      take: 500,
    });

    for (const item of stale) {
      const claimed = await this.prisma.userPresence.updateMany({
        where: {
          userId: item.userId,
          isOnline: true,
          lastSeenAt: item.lastSeenAt,
        },
        data: { isOnline: false },
      });
      if (claimed.count === 1) {
        await this.notifications.publishPresenceEvent({
          userId: item.userId,
          isOnline: false,
          changedAt: new Date(),
        });
      }
    }
  }

  private async assertNotBlocked(userA: string, userB: string) {
    const block = await this.prisma.block.findFirst({
      where: { OR: [{ blockerId: userA, blockedId: userB }, { blockerId: userB, blockedId: userA }] },
      select: { id: true },
    });
    if (block) throw new ForbiddenException('Messaging is unavailable for one of these users.');
  }


  async heartbeat(userId: string) {
    const now = new Date();
    const previous = await this.prisma.userPresence.findUnique({
      where: { userId },
      select: { isOnline: true, lastSeenAt: true },
    });
    const wasOnline = !!previous?.isOnline && !!previous.lastSeenAt &&
      now.getTime() - previous.lastSeenAt.getTime() < 90000;
    const presence = await this.prisma.userPresence.upsert({
      where: { userId },
      create: { userId, lastSeenAt: now, isOnline: true },
      update: { lastSeenAt: now, isOnline: true },
      select: { lastSeenAt: true },
    });
    if (!wasOnline) {
      await this.notifications.publishPresenceEvent({
        userId,
        isOnline: true,
        changedAt: now,
      });
    }
    return { lastSeenAt: presence.lastSeenAt, isOnline: true };
  }

  async goOffline(userId: string) {
    const changed = await this.prisma.userPresence.updateMany({
      where: { userId, isOnline: true },
      data: { isOnline: false },
    });
    if (changed.count > 0) {
      await this.notifications.publishPresenceEvent({
        userId,
        isOnline: false,
        changedAt: new Date(),
      });
    }
    return { isOnline: false };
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
          online: !!lastSeenAt && now - lastSeenAt.getTime() < 90000,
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
        participants: { create: [{ userId, role: ConversationRole.ADMIN }, ...profiles.map((profile) => ({ userId: profile.userId, role: ConversationRole.MEMBER }))] },
      },
      select: { id: true },
    });
    return { conversationId: conversation.id };
  }

  private async assertGroupAdmin(userId: string, conversationId: string) {
    const participant = await this.prisma.conversationParticipant.findFirst({
      where: { conversationId, userId, role: ConversationRole.ADMIN, conversation: { type: ConversationType.GROUP } },
      select: { id: true },
    });
    if (!participant) throw new ForbiddenException('Only group administrators can manage this group.');
  }

  async updateGroupSettings(
    userId: string,
    conversationId: string,
    membersCanSendMessages: boolean,
    membersCanAddMembers: boolean,
  ) {
    if (typeof membersCanSendMessages !== 'boolean' || typeof membersCanAddMembers !== 'boolean') {
      throw new BadRequestException('Both group permission settings must be true or false.');
    }
    await this.assertGroupAdmin(userId, conversationId);
    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: { membersCanSendMessages, membersCanAddMembers },
    });
    return { success: true, membersCanSendMessages, membersCanAddMembers };
  }

  async renameGroup(userId: string, conversationId: string, title: string) {
    const clean = title.trim();
    if (clean.length < 2 || clean.length > 80) throw new BadRequestException('Group name must contain 2 to 80 characters.');
    await this.assertGroupAdmin(userId, conversationId);
    await this.prisma.conversation.update({ where: { id: conversationId }, data: { title: clean } });
    return { success: true, title: clean };
  }

  async addGroupMembers(userId: string, conversationId: string, usernames: string[]) {
    const group = await this.prisma.conversation.findFirst({
      where: { id: conversationId, type: ConversationType.GROUP, participants: { some: { userId } } },
      select: { membersCanAddMembers: true, participants: { select: { userId: true } } },
    });
    if (!group) throw new NotFoundException('Group not found.');
    if (!group.membersCanAddMembers) await this.assertGroupAdmin(userId, conversationId);
    const normalized = [...new Set(usernames.map((name) => name.trim().replace(/^@/, '').toLowerCase()).filter(Boolean))];
    if (normalized.length < 1 || normalized.length > 20) throw new BadRequestException('Choose between 1 and 20 members.');
    const profiles = await this.prisma.profile.findMany({
      where: { usernameNormalized: { in: normalized }, user: { status: 'ACTIVE', deletedAt: null } },
      select: { userId: true, usernameNormalized: true },
    });
    if (profiles.length !== normalized.length) throw new NotFoundException('One or more users could not be found.');
    const existingIds = new Set(group.participants.map((item) => item.userId));
    const toAdd = profiles.filter((profile) => !existingIds.has(profile.userId));
    if (!toAdd.length) throw new BadRequestException('Those users are already group members.');
    for (const member of group.participants) {
      for (const profile of toAdd) await this.assertNotBlocked(member.userId, profile.userId);
    }
    await this.prisma.conversationParticipant.createMany({
      data: toAdd.map((profile) => ({ conversationId, userId: profile.userId, role: ConversationRole.MEMBER })),
      skipDuplicates: true,
    });
    await this.prisma.conversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
    return { success: true, added: toAdd.length };
  }

  async removeGroupMember(userId: string, conversationId: string, username: string) {
    await this.assertGroupAdmin(userId, conversationId);
    const normalized = username.trim().replace(/^@/, '').toLowerCase();
    const target = await this.prisma.profile.findFirst({
      where: { usernameNormalized: normalized }, select: { userId: true },
    });
    if (!target) throw new NotFoundException('Group member not found.');
    if (target.userId === userId) throw new BadRequestException('An administrator cannot remove themselves. Assign another administrator first.');
    const result = await this.prisma.conversationParticipant.deleteMany({
      where: { conversationId, userId: target.userId },
    });
    if (!result.count) throw new NotFoundException('That user is not a member of this group.');
    return { success: true };
  }

  async setGroupAdmin(userId: string, conversationId: string, username: string, isAdmin: boolean) {
    await this.assertGroupAdmin(userId, conversationId);
    const normalized = username.trim().replace(/^@/, '').toLowerCase();
    const target = await this.prisma.profile.findFirst({
      where: { usernameNormalized: normalized }, select: { userId: true },
    });
    if (!target) throw new NotFoundException('Group member not found.');
    const result = await this.prisma.conversationParticipant.updateMany({
      where: { conversationId, userId: target.userId },
      data: { role: isAdmin ? ConversationRole.ADMIN : ConversationRole.MEMBER },
    });
    if (!result.count) throw new NotFoundException('That user is not a member of this group.');
    if (!isAdmin && target.userId === userId) {
      const admins = await this.prisma.conversationParticipant.count({
        where: { conversationId, role: ConversationRole.ADMIN },
      });
      if (admins === 0) {
        await this.prisma.conversationParticipant.update({
          where: { conversationId_userId: { conversationId, userId } },
          data: { role: ConversationRole.ADMIN },
        });
        throw new BadRequestException('A group must always have at least one administrator.');
      }
    }
    return { success: true, role: isAdmin ? 'ADMIN' : 'MEMBER' };
  }

  async transferGroupAdmin(userId: string, conversationId: string, username: string) {
    await this.assertGroupAdmin(userId, conversationId);
    const normalized = username.trim().replace(/^@/, '').toLowerCase();
    const target = await this.prisma.profile.findFirst({
      where: { usernameNormalized: normalized }, select: { userId: true },
    });
    if (!target || target.userId === userId) throw new NotFoundException('Choose another group member.');
    const targetMembership = await this.prisma.conversationParticipant.findUnique({
      where: { conversationId_userId: { conversationId, userId: target.userId } },
      select: { id: true },
    });
    if (!targetMembership) throw new NotFoundException('That user is not a member of this group.');
    await this.prisma.$transaction([
      this.prisma.conversationParticipant.update({
        where: { conversationId_userId: { conversationId, userId: target.userId } },
        data: { role: ConversationRole.ADMIN },
      }),
      this.prisma.conversationParticipant.update({
        where: { conversationId_userId: { conversationId, userId } },
        data: { role: ConversationRole.MEMBER },
      }),
    ]);
    return { success: true, transferredTo: target.userId };
  }

  async leaveGroup(userId: string, conversationId: string) {
    const participant = await this.prisma.conversationParticipant.findUnique({
      where: { conversationId_userId: { conversationId, userId } },
      select: { role: true, conversation: { select: { type: true } } },
    });
    if (!participant || participant.conversation.type !== ConversationType.GROUP) {
      throw new NotFoundException('Group not found.');
    }
    if (participant.role === ConversationRole.ADMIN) {
      const otherAdmins = await this.prisma.conversationParticipant.count({
        where: { conversationId, userId: { not: userId }, role: ConversationRole.ADMIN },
      });
      if (otherAdmins === 0) {
        throw new BadRequestException('Transfer administrator role to another member before leaving.');
      }
    }
    await this.prisma.conversationParticipant.delete({
      where: { conversationId_userId: { conversationId, userId } },
    });
    return { success: true };
  }

  async listConversations(userId: string) {
    const rows = await this.prisma.conversation.findMany({
      where: { participants: { some: { userId } } },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      take: 50,
      select: {
        id: true, type: true, title: true, updatedAt: true,
        membersCanSendMessages: true, membersCanAddMembers: true,
        participants: {
          select: {
            userId: true, lastReadAt: true, role: true,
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
        members: row.type === ConversationType.GROUP
          ? await Promise.all(row.participants.map(async (participant) => {
            const { avatarObjectKey, ...safeProfile } = participant.user.profile ?? {
              displayName: null, username: null, avatarObjectKey: null,
            };
            const avatarUrl = avatarObjectKey
              ? await this.media.createProfileImageDeliveryUrl(participant.userId, avatarObjectKey, MediaPurpose.AVATAR)
              : null;
            return {
              userId: participant.userId,
              role: participant.role,
              profile: { ...safeProfile, avatarUrl },
            };
          }))
          : [],
        memberCount: row.participants.length,
        canManageGroup: me?.role === ConversationRole.ADMIN,
        membersCanSendMessages: row.membersCanSendMessages,
        membersCanAddMembers: row.membersCanAddMembers,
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
      // Video attachments are delivered only through the participant-authorized HLS endpoint.
      downloadUrl: item.kind === MessageAttachmentKind.VIDEO
        ? ''
        : await this.media.createMessageAttachmentDownloadUrl(item.assetId),
    })));
    return { ...message, attachments };
  }

  async createAttachmentPlaybackAuthorization(userId: string, attachmentId: string) {
    const attachment = await this.prisma.messageAttachment.findFirst({
      where: {
        id: attachmentId,
        message: {
          deletedAt: null,
          conversation: { participants: { some: { userId } } },
        },
      },
      select: {
        kind: true,
        asset: {
          select: {
            status: true,
            purpose: true,
            processedObjectKey: true,
            hlsPlaylistObjectKey: true,
            hlsObjectPrefix: true,
          },
        },
      },
    });
    if (!attachment) throw new NotFoundException('Message attachment not found.');
    if (attachment.kind !== MessageAttachmentKind.VIDEO) {
      throw new BadRequestException('HLS playback is only available for video attachments.');
    }
    const asset = attachment.asset;
    if (
      asset.status !== MediaAssetStatus.READY ||
      asset.purpose !== MediaPurpose.CONTENT ||
      !asset.processedObjectKey ||
      !asset.hlsPlaylistObjectKey ||
      !asset.hlsObjectPrefix
    ) {
      throw new NotFoundException('Secure message video is not ready.');
    }
    return this.media.createHlsPlaybackCredentials(
      asset.hlsPlaylistObjectKey,
      asset.hlsObjectPrefix,
    );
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
      select: { type: true, membersCanSendMessages: true, participants: { select: { userId: true, role: true } } },
    });
    if (!conversation) throw new NotFoundException('Conversation not found.');
    const senderMembership = conversation.participants.find((participant) => participant.userId === userId);
    if (conversation.type === ConversationType.GROUP && !conversation.membersCanSendMessages
      && senderMembership?.role !== ConversationRole.ADMIN) {
      throw new ForbiddenException('Only group administrators can send messages in this group.');
    }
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
    for (const participant of conversation.participants) {
      this.notifications.publishMessageEvent(participant.userId, {
        conversationId,
        messageId: message.id,
        senderId: userId,
        createdAt: message.createdAt,
      });
    }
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
