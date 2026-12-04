import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../../prisma/prisma.service';

type JwtPayload = { sub: string; sid: string; iss?: string; aud?: string | string[] };
type AuthenticatedRequest = { headers: { authorization?: string }; user?: { sub: string; roles: string[]; sid: string } };

@Injectable()
export class JwtAuthGuard implements CanActivate {
  constructor(
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
    private readonly prisma: PrismaService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<AuthenticatedRequest>();
    const header = request.headers.authorization;
    if (!header?.startsWith('Bearer ')) throw new UnauthorizedException('Authentication required');
    const token = header.slice(7).trim();
    if (!token) throw new UnauthorizedException('Authentication required');

    try {
      const payload = await this.jwt.verifyAsync<JwtPayload>(token, {
        secret: this.config.getOrThrow<string>('JWT_ACCESS_SECRET'),
        issuer: this.config.get<string>('JWT_ISSUER') ?? 'winna-api',
        audience: this.config.get<string>('JWT_AUDIENCE') ?? 'winna-clients',
      });
      if (!payload.sub || !payload.sid) throw new UnauthorizedException('Invalid access token');
      const session = await this.prisma.session.findFirst({
        where: { id: payload.sid, userId: payload.sub, revokedAt: null, expiresAt: { gt: new Date() } },
        select: { id: true },
      });
      if (!session) throw new UnauthorizedException('Session has expired or been revoked');

      const user = await this.prisma.user.findFirst({
        where: { id: payload.sub, status: 'ACTIVE', deletedAt: null },
        select: { id: true, roles: { select: { role: { select: { code: true } } } } },
      });
      if (!user) throw new UnauthorizedException('Account is not active');
      request.user = { sub: user.id, sid: session.id, roles: user.roles.map((entry) => entry.role.code) };
      return true;
    } catch {
      throw new UnauthorizedException('Invalid or expired access token');
    }
  }
}