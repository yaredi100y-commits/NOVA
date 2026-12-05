import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ContentStatus, ContentVisibility } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreatePlaylistDto } from './dto/create-playlist.dto';
import { UpdatePlaylistDto } from './dto/update-playlist.dto';

@Injectable()
export class PlaylistsService {
  constructor(private readonly prisma: PrismaService) {}

  async list(ownerId: string) {
    return this.prisma.playlist.findMany({
      where: { ownerId },
      orderBy: [{ updatedAt: 'desc' }, { id: 'desc' }],
      include: {
        _count: { select: { items: true } },
        items: {
          orderBy: [{ position: 'asc' }, { createdAt: 'asc' }],
          take: 1,
          select: { content: { select: { id: true, type: true, title: true, body: true } } },
        },
      },
    });
  }

  async create(ownerId: string, input: CreatePlaylistDto) {
    const name = input.name.trim();
    if (!name) throw new BadRequestException('Playlist name is required');
    return this.prisma.playlist.create({
      data: {
        ownerId,
        name,
        description: input.description?.trim() || null,
        visibility: input.visibility ?? ContentVisibility.PRIVATE,
      },
      include: { _count: { select: { items: true } } },
    });
  }

  async get(ownerId: string, playlistId: string) {
    const playlist = await this.prisma.playlist.findFirst({
      where: { id: playlistId, ownerId },
      include: {
        _count: { select: { items: true } },
        items: {
          orderBy: [{ position: 'asc' }, { createdAt: 'asc' }],
          include: {
            content: {
              select: {
                id: true, type: true, status: true, title: true, body: true,
                createdAt: true, publishedAt: true,
              },
            },
          },
        },
      },
    });
    if (!playlist) throw new NotFoundException('Playlist not found');
    return playlist;
  }

  async update(ownerId: string, playlistId: string, input: UpdatePlaylistDto) {
    const existing = await this.prisma.playlist.findFirst({
      where: { id: playlistId, ownerId },
      select: { id: true },
    });
    if (!existing) throw new NotFoundException('Playlist not found');
    const data = {
      ...(input.name !== undefined ? { name: input.name.trim() } : {}),
      ...(input.description !== undefined ? { description: input.description.trim() || null } : {}),
      ...(input.visibility !== undefined ? { visibility: input.visibility } : {}),
    };
    if (data.name !== undefined && !data.name) {
      throw new BadRequestException('Playlist name is required');
    }
    return this.prisma.playlist.update({
      where: { id: playlistId },
      data,
      include: { _count: { select: { items: true } } },
    });
  }

  async remove(ownerId: string, playlistId: string) {
    const deleted = await this.prisma.playlist.deleteMany({
      where: { id: playlistId, ownerId },
    });
    if (deleted.count !== 1) throw new NotFoundException('Playlist not found');
    return { id: playlistId, deleted: true };
  }

  async addItem(ownerId: string, playlistId: string, contentId: string) {
    const playlist = await this.prisma.playlist.findFirst({
      where: { id: playlistId, ownerId },
      select: { id: true },
    });
    if (!playlist) throw new NotFoundException('Playlist not found');

    const content = await this.prisma.contentItem.findFirst({
      where: { id: contentId, authorId: ownerId, status: { not: ContentStatus.ARCHIVED } },
      select: { id: true },
    });
    if (!content) throw new NotFoundException('Your content was not found');

    const duplicate = await this.prisma.playlistItem.findUnique({
      where: { playlistId_contentId: { playlistId, contentId } },
      select: { id: true },
    });
    if (duplicate) throw new ConflictException('Content is already in this playlist');

    const last = await this.prisma.playlistItem.findFirst({
      where: { playlistId },
      orderBy: { position: 'desc' },
      select: { position: true },
    });
    const item = await this.prisma.playlistItem.create({
      data: { playlistId, contentId, position: (last?.position ?? -1) + 1 },
      include: {
        content: {
          select: { id: true, type: true, status: true, title: true, body: true },
        },
      },
    });
    await this.prisma.playlist.update({
      where: { id: playlistId },
      data: { updatedAt: new Date() },
    });
    return item;
  }

  async reorderItems(ownerId: string, playlistId: string, contentIds: string[]) {
    const playlist = await this.prisma.playlist.findFirst({
      where: { id: playlistId, ownerId },
      select: { id: true },
    });
    if (!playlist) throw new NotFoundException('Playlist not found');

    const currentItems = await this.prisma.playlistItem.findMany({
      where: { playlistId },
      select: { contentId: true },
    });
    const currentIds = new Set(currentItems.map((item) => item.contentId));
    if (contentIds.length !== currentIds.size || contentIds.some((id) => !currentIds.has(id))) {
      throw new BadRequestException('The submitted order must contain every playlist item exactly once');
    }

    await this.prisma.$transaction(async (tx) => {
      for (const [position, contentId] of contentIds.entries()) {
        await tx.playlistItem.update({
          where: { playlistId_contentId: { playlistId, contentId } },
          data: { position },
        });
      }
      await tx.playlist.update({ where: { id: playlistId }, data: { updatedAt: new Date() } });
    });

    return { playlistId, contentIds, reordered: true };
  }

  async removeItem(ownerId: string, playlistId: string, contentId: string) {
    const playlist = await this.prisma.playlist.findFirst({
      where: { id: playlistId, ownerId },
      select: { id: true },
    });
    if (!playlist) throw new NotFoundException('Playlist not found');
    const deleted = await this.prisma.playlistItem.deleteMany({
      where: { playlistId, contentId },
    });
    if (deleted.count !== 1) throw new NotFoundException('Playlist item not found');
    await this.prisma.playlist.update({
      where: { id: playlistId },
      data: { updatedAt: new Date() },
    });
    return { playlistId, contentId, removed: true };
  }
}
