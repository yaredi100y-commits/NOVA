import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  ContentStatus,
  ContentType,
  ContentVisibility,
  MediaPurpose,
} from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { FollowRequestsService } from '../social/follow-requests.service';
import { CreateContentDto } from './dto/create-content.dto';
import { UpdateContentDto } from './dto/update-content.dto';
import { MediaStorageService } from '../media/media-storage.service';

@Injectable()
export class ContentService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly follows: FollowRequestsService,
    private readonly media: MediaStorageService,
  ) {}

  private validateContent(type: ContentType, data: {
    title?: string | null;
    body?: string | null;
    mediaObjectKey?: string | null;
  }) {
    if ((type === ContentType.POST && !data.mediaObjectKey?.trim() && !data.body?.trim()) ||
        (type === ContentType.ARTICLE && !data.body?.trim())) {
      throw new BadRequestException('Text content requires a body');
    }
    if (type === ContentType.ARTICLE && !data.title?.trim()) {
      throw new BadRequestException('Articles require a title');
    }
    if ((type === ContentType.VIDEO || type === ContentType.AUDIO) && !data.mediaObjectKey?.trim()) {
      throw new BadRequestException('Video and audio content require a media object key');
    }
    if (data.mediaObjectKey && /^https?:\/\//i.test(data.mediaObjectKey)) {
      throw new BadRequestException('Use a storage object key, not a public URL');
    }
  }

  async create(authorId: string, input: CreateContentDto) {
    this.validateContent(input.type, input);
    const mediaAsset = input.mediaObjectKey
      ? await this.media.getReadyContentAsset(authorId, input.mediaObjectKey)
      : null;
    const thumbnailAsset = input.thumbnailObjectKey
      ? await this.media.getReadyContentAsset(authorId, input.thumbnailObjectKey, MediaPurpose.THUMBNAIL)
      : null;
    const processedMediaKey = mediaAsset?.processedObjectKey ?? null;
    const processedThumbnailKey = thumbnailAsset?.processedObjectKey ?? mediaAsset?.thumbnailObjectKey ?? null;
    const publish = input.publish === true;
    const publishedAt = publish ? new Date() : null;
    const created = await this.prisma.contentItem.create({
      data: {
        authorId,
        type: input.type,
        visibility: input.visibility ?? ContentVisibility.PUBLIC,
        title: input.title?.trim() || null,
        body: input.body?.trim() || null,
        mediaObjectKey: processedMediaKey,
        thumbnailObjectKey: processedThumbnailKey,
        durationSeconds: mediaAsset?.durationSeconds ?? input.durationSeconds,
        allowComments: input.allowComments ?? true,
        allowDownloads: input.allowDownloads ?? true,
        status: publish ? ContentStatus.PUBLISHED : ContentStatus.DRAFT,
        publishedAt,
      },
      include: { author: { select: { id: true, presence: { select: { lastSeenAt: true } }, profile: { select: { displayName: true, username: true, avatarObjectKey: true, isPrivate: true } } } } },
    });
    return this.presentContentItem(created);
  }


  private async presentContentItem<T extends {
    authorId: string;
    type: ContentType;
    mediaObjectKey: string | null;
    thumbnailObjectKey: string | null;
    author?: { id: string; profile?: { avatarObjectKey: string | null } | null; presence?: { lastSeenAt: Date } | null } | null;
  }>(item: T) {
    const { mediaObjectKey, thumbnailObjectKey, author, ...safeItem } = item;
    const media = mediaObjectKey
      ? await this.media.createContentDeliveryUrls(
          item.authorId,
          mediaObjectKey,
          thumbnailObjectKey,
          item.type !== ContentType.VIDEO,
        )
      : null;

    const profile = author?.profile;
    const avatar = author && profile?.avatarObjectKey
      ? await this.media.createProfileImageDeliveryUrl(author.id, profile.avatarObjectKey)
      : null;
    const lastSeenAt = author?.presence?.lastSeenAt ?? null;
    const isOnline = !!lastSeenAt && Date.now() - lastSeenAt.getTime() < 90000;
    const presentedAuthor = author && profile
      ? (() => {
          const { avatarObjectKey, ...safeProfile } = profile;
          return {
            ...author,
            profile: { ...safeProfile, avatarUrl: avatar ?? null, isOnline },
            isOnline,
          };
        })()
      : author;

    return {
      ...safeItem,
      ...(author !== undefined ? { author: presentedAuthor } : {}),
      // Video bytes are delivered only through the authorized HLS playback route.
      media: media && item.type === ContentType.VIDEO ? { ...media, mediaUrl: null } : media,
    };
  }

  async listMine(authorId: string) {
    const items = await this.prisma.contentItem.findMany({
      where: { authorId, status: { not: ContentStatus.ARCHIVED } },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 50,
    });
    return Promise.all(items.map((item) => this.presentContentItem(item)));
  }

  async listUserContent(viewerId: string, authorId: string) {
    const author = await this.prisma.user.findFirst({
      where: { id: authorId, status: 'ACTIVE', deletedAt: null },
      select: { id: true, profile: { select: { isPrivate: true } } },
    });
    if (!author?.profile) throw new NotFoundException('Profile not found');
    if (!(await this.follows.canViewPrivateProfile(viewerId, authorId))) {
      throw new ForbiddenException('Approval is required to view this profile content');
    }
    const candidates = await this.prisma.contentItem.findMany({
      where: {
        authorId,
        status: ContentStatus.PUBLISHED,
        visibility: { in: [ContentVisibility.PUBLIC, ContentVisibility.FOLLOWERS] },
        publishedAt: { not: null },
      },
      orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
      take: 50,
      include: {
        author: {
          select: {
            id: true,
            status: true,
            deletedAt: true,
            presence: { select: { lastSeenAt: true } },
            profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
          },
        },
      },
    });
    const visible = [];
    for (const item of candidates) {
      try {
        await this.assertCanView(viewerId, item);
        visible.push(item);
      } catch (error) {
        if (!(error instanceof ForbiddenException) && !(error instanceof NotFoundException)) throw error;
      }
    }
    return Promise.all(visible.map((item) => this.presentContentItem(item)));
  }

  async getById(viewerId: string, contentId: string) {
    const item = await this.prisma.contentItem.findUnique({
      where: { id: contentId },
      include: { author: { select: { id: true, status: true, deletedAt: true, presence: { select: { lastSeenAt: true } }, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } } },
    });
    if (!item || item.status === ContentStatus.ARCHIVED || item.author.status !== 'ACTIVE' || item.author.deletedAt) {
      throw new NotFoundException('Content not found');
    }
    if (item.authorId !== viewerId) {
      if (item.status !== ContentStatus.PUBLISHED) {
        throw new NotFoundException('Content not found');
      }
      await this.assertCanView(viewerId, item);
    }
    return this.presentContentItem(item);
  }

  async createPlaybackAuthorization(viewerId: string | null, contentId: string) {
    const item = await this.prisma.contentItem.findUnique({
      where: { id: contentId },
      include: { author: { select: { id: true, status: true, deletedAt: true } } },
    });
    if (
      !item ||
      item.type !== ContentType.VIDEO ||
      item.status !== ContentStatus.PUBLISHED ||
      !item.publishedAt ||
      item.author.status !== 'ACTIVE' ||
      item.author.deletedAt
    ) {
      throw new NotFoundException('Video not found');
    }

    if (item.authorId !== viewerId) await this.assertCanView(viewerId, item);
    if (!item.mediaObjectKey) throw new NotFoundException('Video media not found');

    const asset = await this.prisma.mediaAsset.findFirst({
      where: {
        ownerId: item.authorId,
        purpose: MediaPurpose.CONTENT,
        status: 'READY',
        processedObjectKey: item.mediaObjectKey,
        hlsPlaylistObjectKey: { not: null },
        hlsObjectPrefix: { not: null },
      },
      select: { hlsPlaylistObjectKey: true, hlsObjectPrefix: true },
    });
    if (!asset?.hlsPlaylistObjectKey || !asset.hlsObjectPrefix) {
      throw new NotFoundException('HLS playback is not ready');
    }
    return this.media.createHlsPlaybackCredentials(asset.hlsPlaylistObjectKey, asset.hlsObjectPrefix);
  }

  async createAuthorizedDownload(viewerId: string, contentId: string) {
    const item = await this.prisma.contentItem.findUnique({
      where: { id: contentId },
      include: {
        author: { select: { id: true, status: true, deletedAt: true } },
      },
    });
    if (
      !item ||
      item.status === ContentStatus.ARCHIVED ||
      item.author.status !== 'ACTIVE' ||
      item.author.deletedAt
    ) {
      throw new NotFoundException('Video not found');
    }
    if (item.authorId !== viewerId) {
      if (item.status !== ContentStatus.PUBLISHED) {
        throw new NotFoundException('Video not found');
      }
      await this.assertCanView(viewerId, item);
    }
    if (item.type !== ContentType.VIDEO || !item.mediaObjectKey) {
      throw new NotFoundException('Video not found');
    }
    if (item.authorId !== viewerId && !item.allowDownloads) {
      throw new ForbiddenException('The creator has disabled downloads');
    }

    return this.media.createContentDownloadUrl(
      item.authorId,
      item.mediaObjectKey,
    );
  }

  async update(authorId: string, contentId: string, input: UpdateContentDto) {
    const item = await this.prisma.contentItem.findUnique({ where: { id: contentId } });
    if (!item || item.authorId !== authorId || item.status === ContentStatus.ARCHIVED) {
      throw new NotFoundException('Content not found');
    }
    const merged = { ...item, ...input };
    this.validateContent(item.type, merged);
    const mediaAsset = input.mediaObjectKey !== undefined
      ? (input.mediaObjectKey ? await this.media.getReadyContentAsset(authorId, input.mediaObjectKey) : null)
      : undefined;
    const thumbnailAsset = input.thumbnailObjectKey !== undefined
      ? (input.thumbnailObjectKey ? await this.media.getReadyContentAsset(authorId, input.thumbnailObjectKey, MediaPurpose.THUMBNAIL) : null)
      : undefined;
    const processedMediaKey = mediaAsset === undefined ? undefined : mediaAsset?.processedObjectKey ?? null;
    const processedThumbnailKey = thumbnailAsset !== undefined
      ? (thumbnailAsset?.processedObjectKey ?? null)
      : mediaAsset === undefined ? undefined : mediaAsset?.thumbnailObjectKey ?? null;
    const updated = await this.prisma.contentItem.update({
      where: { id: contentId },
      data: {
        ...input,
        title: input.title === undefined ? undefined : input.title.trim() || null,
        body: input.body === undefined ? undefined : input.body.trim() || null,
        mediaObjectKey: processedMediaKey,
        thumbnailObjectKey: processedThumbnailKey,
        durationSeconds: mediaAsset === undefined ? undefined : mediaAsset?.durationSeconds ?? null,
      },
    });
    return this.presentContentItem(updated);
  }

  async publish(authorId: string, contentId: string) {
    const item = await this.prisma.contentItem.findUnique({ where: { id: contentId } });
    if (!item || item.authorId !== authorId || item.status === ContentStatus.ARCHIVED) {
      throw new NotFoundException('Content not found');
    }
    this.validateContent(item.type, item);
    if (item.mediaObjectKey) await this.media.assertReadyContentAsset(authorId, item.mediaObjectKey);
    if (item.thumbnailObjectKey) await this.media.assertReadyThumbnailAsset(authorId, item.thumbnailObjectKey);
    if (item.status === ContentStatus.PUBLISHED) {
      throw new ConflictException('Content is already published');
    }
    const published = await this.prisma.contentItem.update({
      where: { id: contentId },
      data: { status: ContentStatus.PUBLISHED, publishedAt: new Date(), archivedAt: null },
    });
    return this.presentContentItem(published);
  }

  async archive(authorId: string, contentId: string) {
    const changed = await this.prisma.contentItem.updateMany({
      where: { id: contentId, authorId, status: { not: ContentStatus.ARCHIVED } },
      data: { status: ContentStatus.ARCHIVED, archivedAt: new Date() },
    });
    if (changed.count !== 1) throw new NotFoundException('Content not found');
    return { id: contentId, status: ContentStatus.ARCHIVED };
  }

  async publicFeed(
    type?: ContentType,
    cursor?: string,
    requestedLimit?: string,
    mode = 'FOR_YOU',
  ) {
    const normalizedMode = mode.toUpperCase();
    if (!['FOR_YOU', 'TRENDING'].includes(normalizedMode)) {
      throw new BadRequestException('Public feed mode must be FOR_YOU or TRENDING');
    }
    if (type && !Object.values(ContentType).includes(type)) {
      throw new BadRequestException('type must be POST, ARTICLE, VIDEO, or AUDIO');
    }
    const limit = requestedLimit === undefined ? 20 : Number(requestedLimit);
    if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
      throw new BadRequestException('limit must be an integer between 1 and 50');
    }
    if (cursor && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(cursor)) {
      throw new BadRequestException('cursor must be a valid content ID');
    }

    const candidates = await this.prisma.contentItem.findMany({
      where: {
        status: ContentStatus.PUBLISHED,
        visibility: ContentVisibility.PUBLIC,
        publishedAt: normalizedMode === 'TRENDING'
          ? { not: null, gte: new Date(Date.now() - 7 * 24 * 60 * 60 * 1000) }
          : { not: null },
        author: { status: 'ACTIVE', deletedAt: null, profile: { is: { isAgeRestricted: false } } },
        ...(type ? { type } : {}),
      },
      orderBy: normalizedMode === 'TRENDING'
        ? [
            { reactions: { _count: 'desc' } },
            { comments: { _count: 'desc' } },
            { publishedAt: 'desc' },
            { id: 'desc' },
          ]
        : [{ publishedAt: 'desc' }, { id: 'desc' }],
      ...(cursor ? { cursor: { id: cursor }, skip: 1 } : {}),
      take: limit + 1,
      include: {
        author: {
          select: {
            id: true,
            status: true,
            deletedAt: true,
            profile: { select: { displayName: true, username: true, avatarObjectKey: true } },
          },
        },
      },
    });

    const hasMore = candidates.length > limit;
    const page = candidates.slice(0, limit);
    const visible = page.filter((item) =>
      item.author.status === 'ACTIVE' && !item.author.deletedAt && item.author.profile,
    );
    return {
      items: await Promise.all(visible.map((item) => this.presentContentItem(item))),
      nextCursor: hasMore ? page[page.length - 1]?.id ?? null : null,
    };
  }

  async feed(
    viewerId: string,
    type?: ContentType,
    cursor?: string,
    requestedLimit?: string,
    mode = 'FOR_YOU',
  ) {
    const normalizedMode = mode.toUpperCase();
    if (!['FOR_YOU', 'FOLLOWING', 'TRENDING'].includes(normalizedMode)) {
      throw new BadRequestException('mode must be FOR_YOU, FOLLOWING, or TRENDING');
    }
    if (type && !Object.values(ContentType).includes(type)) {
      throw new BadRequestException('type must be POST, ARTICLE, VIDEO, or AUDIO');
    }
    const limit = requestedLimit === undefined ? 20 : Number(requestedLimit);
    if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
      throw new BadRequestException('limit must be an integer between 1 and 50');
    }
    if (cursor && !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(cursor)) {
      throw new BadRequestException('cursor must be a valid content ID');
    }

    const followed = normalizedMode === 'FOLLOWING'
      ? await this.prisma.followRequest.findMany({
          where: { senderId: viewerId, status: 'ACCEPTED' },
          select: { recipientId: true },
        })
      : [];
    const followedIds = followed.map((relation) => relation.recipientId);
    if (normalizedMode === 'FOLLOWING' && followedIds.length === 0) {
      return { items: [], nextCursor: null };
    }
    const mutedCreators = await this.prisma.mute.findMany({
      where: { muterId: viewerId },
      select: { mutedId: true },
    });
    const mutedCreatorIds = mutedCreators.map((item) => item.mutedId);
    const recentWindow = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000);
    const watchHistory = normalizedMode === 'FOR_YOU' && type === ContentType.VIDEO
      ? await this.prisma.contentView.findMany({
          where: {
            userId: viewerId,
            content: { is: { type: ContentType.VIDEO } },
          },
          orderBy: { lastViewedAt: 'desc' },
          take: 50,
          select: {
            contentId: true,
            watchedSeconds: true,
            completed: true,
            content: { select: { authorId: true } },
          },
        })
      : [];
    const viewedContentIds = new Set(watchHistory.map((view) => view.contentId));
    const creatorAffinity = new Map<string, number>();
    for (const view of watchHistory) {
      const authorId = view.content.authorId;
      const score = Math.min(view.watchedSeconds, 60) + (view.completed ? 30 : 0);
      creatorAffinity.set(authorId, (creatorAffinity.get(authorId) ?? 0) + score);
    }
    const candidates = await this.prisma.contentItem.findMany({
      where: {
        status: ContentStatus.PUBLISHED,
        visibility: normalizedMode === 'TRENDING'
          ? ContentVisibility.PUBLIC
          : { in: [ContentVisibility.PUBLIC, ContentVisibility.FOLLOWERS] },
        publishedAt: normalizedMode === 'TRENDING'
          ? { not: null, gte: recentWindow }
          : { not: null },
        authorId: normalizedMode === 'FOLLOWING'
          ? { in: followedIds, notIn: mutedCreatorIds }
          : { notIn: mutedCreatorIds },
        ...(type ? { type } : {}),
      },
      orderBy: normalizedMode === 'TRENDING'
        ? [
            { reactions: { _count: 'desc' } },
            { comments: { _count: 'desc' } },
            { publishedAt: 'desc' },
            { id: 'desc' },
          ]
        : [{ publishedAt: 'desc' }, { id: 'desc' }],
      ...(cursor ? { cursor: { id: cursor }, skip: 1 } : {}),
      take: limit + 1,
      include: { author: { select: { id: true, status: true, deletedAt: true, profile: { select: { displayName: true, username: true, avatarObjectKey: true } } } } },
    });

    const hasMore = candidates.length > limit;
    const page = candidates.slice(0, limit);
    const nextCursor = hasMore ? page[page.length - 1]?.id ?? null : null;
    if (normalizedMode === 'FOR_YOU' && type === ContentType.VIDEO && watchHistory.length > 0) {
      page.sort((left, right) => {
        const leftViewed = viewedContentIds.has(left.id) ? 1 : 0;
        const rightViewed = viewedContentIds.has(right.id) ? 1 : 0;
        if (leftViewed !== rightViewed) return leftViewed - rightViewed;
        const affinityDifference =
          (creatorAffinity.get(right.authorId) ?? 0) -
          (creatorAffinity.get(left.authorId) ?? 0);
        if (affinityDifference !== 0) return affinityDifference;
        return (right.publishedAt?.getTime() ?? 0) - (left.publishedAt?.getTime() ?? 0);
      });
    }
    const visible = [];
    for (const item of page) {
      if (item.author.status !== 'ACTIVE' || item.author.deletedAt || !item.author.profile) continue;
      try {
        await this.assertCanView(viewerId, item);
        visible.push(item);
      } catch (error) {
        if (!(error instanceof ForbiddenException) && !(error instanceof NotFoundException)) throw error;
      }
    }
    return {
      items: await Promise.all(visible.map((item) => this.presentContentItem(item))),
      nextCursor,
    };
  }


  async recordView(
    viewerId: string,
    contentId: string,
    watchedSeconds: number,
    completed = false,
  ) {
    if (watchedSeconds < 3 && !completed) return { recorded: false };

    const item = await this.prisma.contentItem.findUnique({
      where: { id: contentId },
      include: {
        author: { select: { id: true, status: true, deletedAt: true } },
      },
    });
    if (
      !item ||
      item.type !== ContentType.VIDEO ||
      item.status !== ContentStatus.PUBLISHED ||
      item.author.status !== 'ACTIVE' ||
      item.author.deletedAt
    ) {
      throw new NotFoundException('Video not found');
    }
    if (item.authorId !== viewerId) {
      await this.assertCanView(viewerId, item);
    }

    const key = { userId: viewerId, contentId };
    const previous = await this.prisma.contentView.findUnique({
      where: { userId_contentId: key },
      select: { watchedSeconds: true, completed: true },
    });
    const saved = await this.prisma.contentView.upsert({
      where: { userId_contentId: key },
      create: {
        ...key,
        watchedSeconds,
        completed,
        lastViewedAt: new Date(),
      },
      update: {
        watchedSeconds: Math.max(previous?.watchedSeconds ?? 0, watchedSeconds),
        completed: Boolean(previous?.completed || completed),
        lastViewedAt: new Date(),
      },
      select: { watchedSeconds: true, completed: true, lastViewedAt: true },
    });
    return { recorded: true, ...saved };
  }

  async assertCanView(viewerId: string | null, item: {
    authorId: string;
    visibility: ContentVisibility;
  }) {
    if (item.authorId !== viewerId) {
      const [author, viewer] = await Promise.all([
        this.prisma.profile.findUnique({
          where: { userId: item.authorId },
          select: { isAgeRestricted: true, isPrivate: true },
        }),
        viewerId
          ? this.prisma.user.findUnique({ where: { id: viewerId }, select: { ageBand: true } })
          : Promise.resolve(null),
      ]);
      // Unknown age status is never sufficient for an 18+ audience.
      if (author?.isAgeRestricted && viewer?.ageBand !== 'ADULT') {
        throw new ForbiddenException('This account is restricted to viewers aged 18 and older');
      }
      // Guests may view only public content on public profiles.
      if (!viewerId) {
        if (!author || author.isPrivate || item.visibility !== ContentVisibility.PUBLIC) {
          throw new ForbiddenException('Sign in and obtain access to view this content');
        }
        return;
      }
    }
    if (item.visibility === ContentVisibility.PRIVATE) {
      throw new ForbiddenException('This content is private');
    }
    if (viewerId && !(await this.follows.canViewPrivateProfile(viewerId, item.authorId))) {
      throw new ForbiddenException('Access to this profile content is restricted');
    }
    if (item.visibility === ContentVisibility.FOLLOWERS && item.authorId !== viewerId) {
      if (!viewerId) throw new ForbiddenException('Following this account is required to view this content');
      const accepted = await this.prisma.followRequest.findFirst({
        where: { senderId: viewerId, recipientId: item.authorId, status: 'ACCEPTED' },
        select: { id: true },
      });
      if (!accepted) throw new ForbiddenException('Following this account is required to view this content');
    }
  }
}