import {
  BadRequestException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { LiveSessionStatus } from '@prisma/client';
import { AccessToken, RoomServiceClient, WebhookReceiver } from 'livekit-server-sdk';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class LiveSessionsService {
  private readonly roomService: RoomServiceClient | null;
  private readonly livekitUrl: string | null;

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
  ) {
    const rawUrl = this.config.get<string>('LIVEKIT_URL')?.trim();
    const apiKey = this.config.get<string>('LIVEKIT_API_KEY')?.trim();
    const apiSecret = this.config.get<string>('LIVEKIT_API_SECRET')?.trim();

    this.livekitUrl = rawUrl || null;
    this.roomService =
      rawUrl && apiKey && apiSecret
        ? new RoomServiceClient(
            rawUrl.replace(/^wss:/, 'https:').replace(/^ws:/, 'http:'),
            apiKey,
            apiSecret,
          )
        : null;
  }

  private credentials() {
    const apiKey = this.config.get<string>('LIVEKIT_API_KEY')?.trim();
    const apiSecret = this.config.get<string>('LIVEKIT_API_SECRET')?.trim();
    if (!this.livekitUrl || !apiKey || !apiSecret || !this.roomService) {
      throw new ServiceUnavailableException('Live streaming is not configured');
    }
    return { apiKey, apiSecret };
  }

  private async issueToken(
    userId: string,
    roomName: string,
    canPublish: boolean,
  ) {
    const { apiKey, apiSecret } = this.credentials();
    const token = new AccessToken(apiKey, apiSecret, {
      identity: userId,
      ttl: 10 * 60,
    });
    token.addGrant({
      roomJoin: true,
      room: roomName,
      canPublish,
      canSubscribe: true,
      canPublishData: canPublish,
    });
    return token.toJwt();
  }

  async handleWebhook(rawBody: string, authorization?: string) {
    const apiKey = this.config.get<string>('LIVEKIT_API_KEY')?.trim();
    const apiSecret = this.config.get<string>('LIVEKIT_API_SECRET')?.trim();
    if (!apiKey || !apiSecret) {
      throw new ServiceUnavailableException('Live streaming is not configured');
    }

    let event;
    try {
      event = await new WebhookReceiver(apiKey, apiSecret).receive(
        rawBody,
        authorization,
      );
    } catch {
      throw new UnauthorizedException('Invalid LiveKit webhook signature');
    }

    if (event.event === 'room_finished' && event.room?.name) {
      await this.prisma.liveSession.updateMany({
        where: {
          id: event.room.name,
          status: LiveSessionStatus.LIVE,
        },
        data: {
          status: LiveSessionStatus.ENDED,
          endedAt: new Date(),
        },
      });
    }

    return { received: true };
  }

  async start(userId: string, title?: string) {
    const normalizedTitle = title?.trim() || null;
    if (normalizedTitle && normalizedTitle.length > 120) {
      throw new BadRequestException('Live title must be 120 characters or fewer');
    }

    const { apiKey: _apiKey } = this.credentials();
    void _apiKey;

    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: { id: true },
    });
    if (!user) throw new NotFoundException('Active user not found');

    const session = await this.prisma.$transaction(async (tx) => {
      await tx.liveSession.updateMany({
        where: { userId, status: LiveSessionStatus.LIVE },
        data: { status: LiveSessionStatus.ENDED, endedAt: new Date() },
      });
      return tx.liveSession.create({
        data: { userId, title: normalizedTitle },
        select: { id: true, title: true, status: true, startedAt: true },
      });
    });

    try {
      await this.roomService!.createRoom({
        name: session.id,
        emptyTimeout: 5 * 60,
        maxParticipants: 500,
      });
      const token = await this.issueToken(userId, session.id, true);
      return {
        session,
        serverUrl: this.livekitUrl,
        roomName: session.id,
        token,
        tokenExpiresInSeconds: 600,
      };
    } catch {
      await this.prisma.liveSession.update({
        where: { id: session.id },
        data: { status: LiveSessionStatus.ENDED, endedAt: new Date() },
      });
      throw new ServiceUnavailableException('Unable to start LiveKit room');
    }
  }

  async join(userId: string, sessionId: string) {
    this.credentials();
    const session = await this.prisma.liveSession.findFirst({
      where: {
        id: sessionId,
        status: LiveSessionStatus.LIVE,
        user: { status: 'ACTIVE', deletedAt: null },
      },
      select: { id: true, title: true, startedAt: true, userId: true },
    });
    if (!session) throw new NotFoundException('Live session is no longer available');

    const token = await this.issueToken(userId, session.id, false);
    return {
      session,
      serverUrl: this.livekitUrl,
      roomName: session.id,
      token,
      tokenExpiresInSeconds: 600,
      role: 'viewer',
    };
  }

  async end(userId: string) {
    const active = await this.prisma.liveSession.findFirst({
      where: { userId, status: LiveSessionStatus.LIVE },
      select: { id: true },
    });
    if (!active) return { isLive: false };

    try {
      this.credentials();
      await this.roomService!.deleteRoom(active.id);
    } catch {
      // Mark the database session ended even if the provider room already expired.
    }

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
