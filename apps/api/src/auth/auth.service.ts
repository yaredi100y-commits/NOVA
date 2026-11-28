import { ConflictException, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { randomBytes, createHash } from 'node:crypto';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
  ) {}

  async register(dto: RegisterDto) {
    const email = dto.email.trim().toLowerCase();
    const username = dto.username.trim().toLowerCase();
    const existing = await this.prisma.user.findFirst({
      where: { OR: [{ emailNormalized: email }, { profile: { is: { usernameNormalized: username } } }] },
      select: { id: true },
    });
    if (existing) throw new ConflictException('Account details are unavailable');

    const passwordHash = await bcrypt.hash(dto.password, 12);
    const user = await this.prisma.user.create({
      data: {
        email,
        emailNormalized: email,
        passwordHash,
        status: 'PENDING',
        profile: {
          create: {
            displayName: dto.displayName.trim(),
            username: dto.username.trim(),
            usernameNormalized: username,
            accountType: 'PERSONAL',
          },
        },
      },
      select: { id: true, status: true, createdAt: true },
    });
    return {
      user,
      message: 'Registration received. Account verification is required before sign-in.',
    };
  }

  async login(dto: LoginDto) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { emailNormalized: email },
      select: { id: true, passwordHash: true, status: true },
    });
    if (!user?.passwordHash) throw new UnauthorizedException('Invalid email or password');
    const matches = await bcrypt.compare(dto.password, user.passwordHash);
    if (!matches) throw new UnauthorizedException('Invalid email or password');
    if (user.status !== 'ACTIVE') {
      throw new UnauthorizedException('Account is not active. Complete verification or contact support.');
    }

    const accessToken = await this.jwt.signAsync(
      { sub: user.id },
      {
        secret: this.config.getOrThrow<string>('JWT_ACCESS_SECRET'),
        expiresIn: '15m',
        issuer: 'nova-api',
        audience: 'nova-clients',
      },
    );
    const rawRefreshToken = randomBytes(48).toString('base64url');
    const tokenHash = createHash('sha256').update(rawRefreshToken).digest('hex');
    const expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
    const session = await this.prisma.session.create({
      data: { userId: user.id, tokenHash, expiresAt },
      select: { id: true, expiresAt: true },
    });
    return { accessToken, refreshToken: rawRefreshToken, tokenType: 'Bearer', expiresIn: 900, session };
  }
}