import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { CommentStatus, ReactionType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { ContentService } from '../content/content.service';
import { CreateCommentDto } from './dto/create-comment.dto';
import { NotificationsService } from '../notifications/notifications.service';
import { NotificationType } from '@prisma/client';

@Injectable()
export class EngagementService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly content: ContentService,
    private readonly notifications: NotificationsService,
  ) {}

  private validateCursor(cursor?: string) {
    if (cursor && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(cursor)) {
      throw new BadRequestException('cursor must be a valid UUID');
    }
  }

  private async assertInteractionAllowed(actorId: string, ownerId: string) {
    if (actorId === ownerId) return;
    const block = await this.prisma.block.findFirst({
      where: {
        OR: [
          { blockerId: actorId, blockedId: ownerId },
          { blockerId: ownerId, blockedId: actorId },
        ],
      },
      select: { id: true },
    });
    if (block) throw new ForbiddenException('This interaction is unavailable');
  }

  async getCommentContext(viewerId: string, commentId: string) {
    const comment = await this.prisma.comment.findFirst({
      where: { id: commentId, status: CommentStatus.ACTIVE },
      select: { id: true, contentId: true, parentId: true },
    });
    if (!comment) throw new NotFoundException('Comment not found');
    await this.content.getById(viewerId, comment.contentId);
    return {
      contentId: comment.contentId,
      commentId: comment.id,
      rootCommentId: comment.parentId ?? comment.id,
    };
  }

  async listComments(viewerId: string, contentId: string, cursor?: string, requestedLimit?: string) {
    this.validateCursor(cursor);
    const limit = requestedLimit === undefined ? 20 : Number(requestedLimit);
    if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
      throw new BadRequestException('limit must be an integer between 1 and 50');
    }
    await this.content.getById(viewerId, contentId);
    const [blockedByMe, blockingMe] = await Promise.all([
      this.prisma.block.findMany({ where: { blockerId: viewerId }, select: { blockedId: true } }),
      this.prisma.block.findMany({ where: { blockedId: viewerId }, select: { blockerId: true } }),
    ]);
    const blockedIds = [...new Set([
      ...blockedByMe.map((block) => block.blockedId),
      ...blockingMe.map((block) => block.blockerId),
    ])];
    const roots = await this.prisma.comment.findMany({
      where: {
        contentId,
        parentId: null,
        status: CommentStatus.ACTIVE,
        authorId: { notIn: blockedIds },
        author: { is: { status: 'ACTIVE', deletedAt: null } },
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      ...(cursor ? { cursor: { id: cursor }, skip: 1 } : {}),
      take: limit + 1,
      include: {
        author: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
        _count: { select: { reactions: true, replies: true } },
        reactions: { where: { userId: viewerId }, select: { type: true } },
        replies: {
          where: {
            status: CommentStatus.ACTIVE,
            authorId: { notIn: blockedIds },
            author: { is: { status: 'ACTIVE', deletedAt: null } },
          },
          orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
          take: 10,
          include: {
            author: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
            _count: { select: { reactions: true } },
            reactions: { where: { userId: viewerId }, select: { type: true } },
          },
        },
      },
    });
    const hasMore = roots.length > limit;
    const items = roots.slice(0, limit);
    return {
      items,
      nextCursor: hasMore ? items[items.length - 1]?.id ?? null : null,
    };
  }

  async createComment(authorId: string, contentId: string, input: CreateCommentDto) {
    const item = await this.content.getById(authorId, contentId);
    if (!item.allowComments) throw new ForbiddenException('Comments are disabled for this content');
    await this.assertInteractionAllowed(authorId, item.authorId);
    const comment = await this.prisma.comment.create({
      data: { contentId, authorId, body: input.body.trim() },
      include: {
        author: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    await this.notifications.create({
      recipientId: item.authorId,
      actorId: authorId,
      type: NotificationType.COMMENT,
      title: 'New comment',
      body: 'Someone commented on your content.',
      resourceType: 'COMMENT',
      resourceId: comment.id,
    });
    return comment;
  }

  async reply(authorId: string, parentId: string, input: CreateCommentDto) {
    const parent = await this.prisma.comment.findFirst({
      where: { id: parentId, status: CommentStatus.ACTIVE, parentId: null },
      include: { content: true },
    });
    if (!parent) throw new NotFoundException('Comment not found');
    const item = await this.content.getById(authorId, parent.contentId);
    if (!item.allowComments) throw new ForbiddenException('Comments are disabled for this content');
    await this.assertInteractionAllowed(authorId, item.authorId);
    await this.assertInteractionAllowed(authorId, parent.authorId);
    const reply = await this.prisma.comment.create({
      data: { contentId: parent.contentId, parentId, authorId, body: input.body.trim() },
      include: {
        author: { select: { id: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } },
      },
    });
    await this.notifications.create({
      recipientId: parent.authorId,
      actorId: authorId,
      type: NotificationType.REPLY,
      title: 'New reply',
      body: 'Someone replied to your comment on a post or clip.',
      resourceType: 'COMMENT',
      resourceId: reply.id,
    });
    return reply;
  }

  async updateComment(authorId: string, commentId: string, input: CreateCommentDto) {
    const changed = await this.prisma.comment.updateMany({
      where: { id: commentId, authorId, status: CommentStatus.ACTIVE },
      data: { body: input.body.trim() },
    });
    if (changed.count !== 1) throw new NotFoundException('Comment not found');
    return this.prisma.comment.findUnique({ where: { id: commentId } });
  }

  async deleteComment(authorId: string, commentId: string) {
    const changed = await this.prisma.comment.updateMany({
      where: { id: commentId, authorId, status: CommentStatus.ACTIVE },
      data: { status: CommentStatus.DELETED, body: '[deleted]', deletedAt: new Date() },
    });
    if (changed.count !== 1) throw new NotFoundException('Comment not found');
    return { id: commentId, status: CommentStatus.DELETED };
  }

  async setContentReaction(userId: string, contentId: string, type: ReactionType) {
    const item = await this.content.getById(userId, contentId);
    await this.assertInteractionAllowed(userId, item.authorId);
    const existing = await this.prisma.contentReaction.findUnique({
      where: { contentId_userId: { contentId, userId } },
      select: { id: true },
    });
    const reaction = await this.prisma.contentReaction.upsert({
      where: { contentId_userId: { contentId, userId } },
      create: { contentId, userId, type },
      update: { type },
      select: { contentId: true, type: true, createdAt: true, updatedAt: true },
    });
    if (!existing) {
      await this.notifications.create({
        recipientId: item.authorId,
        actorId: userId,
        type: NotificationType.CONTENT_REACTION,
        title: 'New reaction',
        body: 'Someone reacted to your content.',
        resourceType: 'CONTENT',
        resourceId: contentId,
      });
    }
    return reaction;
  }

  async removeContentReaction(userId: string, contentId: string) {
    const item = await this.content.getById(userId, contentId);
    await this.assertInteractionAllowed(userId, item.authorId);
    await this.prisma.contentReaction.deleteMany({ where: { contentId, userId } });
    return { contentId, reacted: false };
  }

  async setCommentReaction(userId: string, commentId: string, type: ReactionType) {
    const comment = await this.prisma.comment.findFirst({
      where: { id: commentId, status: CommentStatus.ACTIVE },
    });
    if (!comment) throw new NotFoundException('Comment not found');
    const item = await this.content.getById(userId, comment.contentId);
    await this.assertInteractionAllowed(userId, item.authorId);
    await this.assertInteractionAllowed(userId, comment.authorId);
    const existing = await this.prisma.commentReaction.findUnique({
      where: { commentId_userId: { commentId, userId } },
      select: { id: true },
    });
    const reaction = await this.prisma.commentReaction.upsert({
      where: { commentId_userId: { commentId, userId } },
      create: { commentId, userId, type },
      update: { type },
      select: { commentId: true, type: true, createdAt: true, updatedAt: true },
    });
    if (!existing) {
      await this.notifications.create({
        recipientId: comment.authorId,
        actorId: userId,
        type: NotificationType.COMMENT_REACTION,
        title: 'New comment reaction',
        body: 'Someone reacted to your comment.',
        resourceType: 'COMMENT',
        resourceId: commentId,
      });
    }
    return reaction;
  }

  async removeCommentReaction(userId: string, commentId: string) {
    const comment = await this.prisma.comment.findFirst({
      where: { id: commentId, status: CommentStatus.ACTIVE },
    });
    if (!comment) throw new NotFoundException('Comment not found');
    const item = await this.content.getById(userId, comment.contentId);
    await this.assertInteractionAllowed(userId, item.authorId);
    await this.assertInteractionAllowed(userId, comment.authorId);
    await this.prisma.commentReaction.deleteMany({ where: { commentId, userId } });
    return { commentId, reacted: false };
  }

  async saveContent(userId: string, contentId: string) {
    await this.content.getById(userId, contentId);
    const saved = await this.prisma.savedContent.upsert({
      where: { userId_contentId: { userId, contentId } },
      create: { userId, contentId },
      update: {},
      select: { contentId: true, createdAt: true },
    });
    return { ...saved, saved: true };
  }

  async removeSavedContent(userId: string, contentId: string) {
    await this.prisma.savedContent.deleteMany({ where: { userId, contentId } });
    return { contentId, saved: false };
  }

  async listSavedContent(userId: string) {
    const records = await this.prisma.savedContent.findMany({
      where: { userId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 100,
      select: { contentId: true, createdAt: true },
    });
    const visible = await Promise.all(records.map(async (record) => {
      try {
        const content = await this.content.getById(userId, record.contentId);
        return { contentId: record.contentId, savedAt: record.createdAt, content };
      } catch {
        return null;
      }
    }));
    return { items: visible.filter((item) => item !== null) };
  }

  async recordContentShare(userId: string, contentId: string) {
    const item = await this.content.getById(userId, contentId);
    await this.assertInteractionAllowed(userId, item.authorId);
    await this.prisma.contentShare.create({ data: { userId, contentId } });
    const shares = await this.prisma.contentShare.count({ where: { contentId } });
    return { contentId, shares, recorded: true };
  }

  async getEngagement(viewerId: string, contentId: string) {
    await this.content.getById(viewerId, contentId);
    const [reactionGroups, commentCount, ownReaction, savedRecord, saveCount, shareCount] = await Promise.all([
      this.prisma.contentReaction.groupBy({
        by: ['type'],
        where: { contentId },
        _count: { _all: true },
      }),
      this.prisma.comment.count({ where: { contentId, status: CommentStatus.ACTIVE } }),
      this.prisma.contentReaction.findUnique({
        where: { contentId_userId: { contentId, userId: viewerId } },
        select: { type: true },
      }),
      this.prisma.savedContent.findUnique({
        where: { userId_contentId: { userId: viewerId, contentId } },
        select: { id: true },
      }),
      this.prisma.savedContent.count({ where: { contentId } }),
      this.prisma.contentShare.count({ where: { contentId } }),
    ]);
    const reactions: Record<string, number> = Object.fromEntries(
      Object.values(ReactionType).map((type) => [
        type,
        reactionGroups.find((group) => group.type === type)?._count._all ?? 0,
      ]),
    );
    return {
      contentId,
      comments: commentCount,
      reactions,
      totalReactions: Object.values(reactions).reduce((sum, count) => sum + count, 0),
      likes: reactions[ReactionType.LIKE] ?? 0,
      myReaction: ownReaction?.type ?? null,
      isSaved: savedRecord !== null,
      saves: saveCount,
      shares: shareCount,
    };
  }
}
