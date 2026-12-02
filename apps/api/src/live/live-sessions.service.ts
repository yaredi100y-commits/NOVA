import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { LiveSessionStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class LiveSessionsService {
  constructor(private readonly prisma: PrismaService) {}

  async start(userId: string, title?: string) {
    const normalizedTitle = title?.trim() || null;
    if (normalizedTitle && normalizedTitle.length > 120) {
      throw new BadRequestException('Live title must be 120 characters or fewer');
    }

    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: { id: true },
    });
    if (!user) throw new NotFoundException('Active user not found');

    return this.prisma.$transaction(async (tx) => {
      await tx.liveSession.updateMany({
        where: { userId, status: LiveSessionStatus.LIVE },
        data: { status: LiveSessionStatus.ENDED, endedAt: new Date() },
      });
      return tx.liveSession.create({
        data: { userId, title: normalizedTitle },
        select: { id: true, title: true, status: true, startedAt: true },
      });
    });
  }

  async end(userId: string) {
    const active = await this.prisma.liveSession.findFirst({
      where: { userId, status: LiveSessionStatus.LIVE },
      select: { id: true },
    });
    if (!active) return { isLive: false };

    await this.prisma.liveSession.update({
      where: { id: active.id },
      data: { status: LiveSessionStatus.ENDED, endedAt: new Date() },
    });
    return { id: active.id, isLive: false };
  }

  async active() {
    const sessions = await this.prisma.liveSession.findMany({
      where: {
        status: LiveSessionStatus.LIVE,
        user: { status: 'ACTIVE', deletedAt: null },
      },
      orderBy: { startedAt: 'desc' },
      take: 100,
      select: {
        id: true,
        title: true,
        startedAt: true,
        user: {
          select: {
            id: true,
            profile: { select: { displayName: true, username: true } },
          },
        },
      },
    });
    return sessions.map((session) => ({
      id: session.id,
      title: session.title,
      startedAt: session.startedAt,
      userId: session.user.id,
      displayName: session.user.profile?.displayName ?? 'WINNA user',
      username: session.user.profile?.username ?? '',
    }));
  }

  async status(userId: string) {
    const session = await this.prisma.liveSession.findFirst({
      where: { userId, status: LiveSessionStatus.LIVE },
      orderBy: { startedAt: 'desc' },
      select: { id: true, title: true, status: true, startedAt: true },
    });
    return { isLive: Boolean(session), session };
  }
}
