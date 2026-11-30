import {
  ForbiddenException, Injectable, NotFoundException, BadRequestException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class MessagingService {
  constructor(private readonly prisma: PrismaService) {}

  private async assertNotBlocked(userA: string, userB: string) {
    const block = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: userA, blockedId: userB },
          { blockerId: userB, blockedId: userA },
        ],
      },
      select: { id: true },
    });
    if (block) throw new ForbiddenException('Messaging is unavailable for this user.');
  }

  async startConversation(userId: string, username: string) {
    const normalized = username.trim().replace(/^@/, '').toLowerCase();
    const target = await this.prisma.profile.findFirst({
      where: {
        usernameNormalized: normalized,
        user: { status: 'ACTIVE', deletedAt: null },
      },
      select: { userId: true },
    });
    if (!target) throw new NotFoundException('User not found.');
    if (target.userId === userId) throw new BadRequestException('You cannot message yourself.');
    await this.assertNotBlocked(userId, target.userId);

    const [first, second] = [userId, target.userId].sort();
    const directKey = `${first}:${second}`;
    const conversation = await this.prisma.conversation.upsert({
      where: { directKey },
      create: {
        directKey,
        participants: {
          create: [{ userId }, { userId: target.userId }],
        },
      },
      update: {},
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
        id: true,
        updatedAt: true,
        participants: {
          where: { userId: { not: userId } },
          select: {
            userId: true,
            user: {
              select: {
                profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
              },
            },
          },
        },
        messages: {
          where: { deletedAt: null },
          orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
          take: 1,
          select: { id: true, senderId: true, body: true, createdAt: true },
        },
      },
    });
    return rows.map((row) => ({
      id: row.id,
      updatedAt: row.updatedAt,
      otherParticipant: row.participants[0] ?? null,
      lastMessage: row.messages[0] ?? null,
    }));
  }

  async listMessages(userId: string, conversationId: string) {
    const participant = await this.prisma.conversationParticipant.findUnique({
      where: { conversationId_userId: { conversationId, userId } },
      select: { id: true },
    });
    if (!participant) throw new NotFoundException('Conversation not found.');
    const [messages] = await Promise.all([
      this.prisma.directMessage.findMany({
        where: { conversationId, deletedAt: null },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 100,
        select: {
          id: true, senderId: true, body: true, createdAt: true, editedAt: true,
          sender: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
        },
      }),
      this.markRead(userId, conversationId),
    ]);
    return messages.reverse();
  }

  async sendMessage(userId: string, conversationId: string, body: string) {
    const text = body.trim();
    if (!text) throw new BadRequestException('Message cannot be empty.');
    const participants = await this.prisma.conversationParticipant.findMany({
      where: { conversationId },
      select: { userId: true },
    });
    if (!participants.some((participant) => participant.userId === userId)) {
      throw new NotFoundException('Conversation not found.');
    }
    const recipient = participants.find((participant) => participant.userId !== userId);
    if (!recipient) throw new NotFoundException('Conversation not found.');
    await this.assertNotBlocked(userId, recipient.userId);
    const message = await this.prisma.directMessage.create({
      data: { conversationId, senderId: userId, body: text },
      select: {
        id: true, senderId: true, body: true, createdAt: true,
        sender: { select: { profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: { updatedAt: new Date() },
    });
    return message;
  }

  async markRead(userId: string, conversationId: string) {
    const result = await this.prisma.conversationParticipant.updateMany({
      where: { conversationId, userId },
      data: { lastReadAt: new Date() },
    });
    if (result.count === 0) throw new NotFoundException('Conversation not found.');
    return { success: true };
  }
}
