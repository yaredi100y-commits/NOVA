import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  UnauthorizedException,
  forwardRef,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { ConfigService } from '@nestjs/config';
import { randomBytes, randomInt, createHash, createHmac, timingSafeEqual } from 'node:crypto';
import * as bcrypt from 'bcrypt';
import { PrismaService } from '../prisma/prisma.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';
import { VerifyCodeDto } from './dto/verify-code.dto';
import { RequestResetDto } from './dto/request-reset.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';
import { ChangePasswordDto } from './dto/change-password.dto';
import { AccountDeletionPasswordDto } from './dto/account-deletion-password.dto';
import { EmailDeliveryService } from './email-delivery.service';
import { HttpMetricsService } from '../health/http-metrics.service';
import { SecurityAuditService } from '../security/security-audit.service';
import { NotificationsService } from '../notifications/notifications.service';
import { NotificationsService } from '../notifications/notifications.service';

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
    private readonly config: ConfigService,
    private readonly email: EmailDeliveryService,
    private readonly securityMetrics: HttpMetricsService,
    private readonly securityAudit: SecurityAuditService,
    @Inject(forwardRef(() => NotificationsService))
    private readonly notifications: NotificationsService,
    @InjectQueue('account-deletion') private readonly accountDeletionQueue: Queue,
  ) {}

  private hashCode(userId: string, purpose: string, code: string): string {
    const secret = this.config.getOrThrow<string>('OTP_HASH_SECRET');
    return createHmac('sha256', secret).update(`${userId}:${purpose}:${code}`).digest('hex');
  }

  private async issueCode(userId: string, email: string, purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET') {
    const code = randomInt(0, 1_000_000).toString().padStart(6, '0');
    const now = new Date();
    await this.prisma.$transaction([
      this.prisma.verificationCode.updateMany({
        where: { userId, purpose, consumedAt: null },
        data: { consumedAt: now },
      }),
      this.prisma.verificationCode.create({
        data: {
          userId,
          purpose,
          codeHash: this.hashCode(userId, purpose, code),
          expiresAt: new Date(now.getTime() + 10 * 60 * 1000),
        },
      }),
    ]);
    await this.email.sendCode(email, purpose, code);
  }

  private async consumeCode(email: string, purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET', code: string) {
    const normalizedEmail = email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { emailNormalized: normalizedEmail },
      select: { id: true, status: true },
    });
    if (!user) throw new BadRequestException('Invalid or expired code');

    const record = await this.prisma.verificationCode.findFirst({
      where: {
        userId: user.id,
        purpose,
        consumedAt: null,
        expiresAt: { gt: new Date() },
        attempts: { lt: 5 },
      },
      orderBy: { createdAt: 'desc' },
    });
    if (!record) throw new BadRequestException('Invalid or expired code');

    const expected = Buffer.from(record.codeHash, 'hex');
    const supplied = Buffer.from(this.hashCode(user.id, purpose, code), 'hex');
    const matches = expected.length === supplied.length && timingSafeEqual(expected, supplied);
    // Atomically consume/increment only while the code is still active.
    // This prevents parallel requests from reusing a valid code or bypassing
    // the five-attempt limit through a read-then-write race.
    const updated = await this.prisma.verificationCode.updateMany({
      where: {
        id: record.id,
        consumedAt: null,
        expiresAt: { gt: new Date() },
        attempts: { lt: 5 },
      },
      data: {
        attempts: { increment: 1 },
        ...(matches ? { consumedAt: new Date() } : {}),
      },
    });
    if (updated.count !== 1 || !matches) {
      throw new BadRequestException('Invalid or expired code');
    }
    return user;
  }

  async register(dto: RegisterDto) {
    const email = dto.email.trim().toLowerCase();
    const username = dto.username.trim().toLowerCase();
    const birthDate = new Date(`${dto.dateOfBirth}T00:00:00.000Z`);
    if (birthDate.toISOString().slice(0, 10) !== dto.dateOfBirth) {
      throw new BadRequestException('Enter a valid date of birth.');
    }
    const today = new Date();
    let age = today.getUTCFullYear() - birthDate.getUTCFullYear();
    const birthdayHasPassed = today.getUTCMonth() > birthDate.getUTCMonth() ||
      (today.getUTCMonth() === birthDate.getUTCMonth() && today.getUTCDate() >= birthDate.getUTCDate());
    if (!birthdayHasPassed) age -= 1;
    if (age < 14) throw new BadRequestException('You must be at least 14 years old to create a WINNA account.');
    const ageBand = age < 18 ? 'UNDER_18' : 'ADULT';
    const existing = await this.prisma.user.findFirst({
      where: { OR: [{ emailNormalized: email }, { profile: { is: { usernameNormalized: username } } }] },
      select: { id: true },
    });
    if (existing) throw new ConflictException('Account details are unavailable');

    if (Buffer.byteLength(dto.password, 'utf8') > 72) {
      throw new BadRequestException('Password must not exceed 72 UTF-8 bytes.');
    }
    const passwordHash = await bcrypt.hash(dto.password, 12);
    let user: { id: string; status: string; createdAt: Date };
    try {
      user = await this.prisma.user.create({
        data: {
          email,
          emailNormalized: email,
          passwordHash,
          ageBand,
          status: 'PENDING',
          profile: {
            create: {
              displayName: dto.displayName.trim(),
              username: dto.username.trim(),
              usernameNormalized: username,
              accountType: 'PERSONAL',
            },
          },
          consents: {
            create: [
              { purpose: 'TERMS_OF_USE', policyVersion: 'v1', granted: true },
              { purpose: 'PRIVACY_POLICY', policyVersion: 'v1', granted: true },
            ],
          },
        },
        select: { id: true, status: true, createdAt: true },
      });
    } catch (error) {
      // Unique indexes are the final authority under concurrent requests:
      // the preflight lookup above alone cannot prevent a registration race.
      if (
        typeof error === 'object' &&
        error !== null &&
        'code' in error &&
        error.code === 'P2002'
      ) {
        throw new ConflictException('Account details are unavailable');
      }
      throw error;
    }
    await this.issueCode(user.id, email, 'EMAIL_VERIFICATION');
    return { user, message: 'Check your email for a verification code.' };
  }

  private async createSessionTokens(userId: string, userAgent?: string) {
    const rawRefreshToken = randomBytes(48).toString('base64url');
    const tokenHash = createHash('sha256').update(rawRefreshToken).digest('hex');
    const expiresAt = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
    const session = await this.prisma.session.create({
      data: {
        userId,
        tokenHash,
        expiresAt,
        lastUsedAt: new Date(),
        userAgent: userAgent?.slice(0, 512) ?? null,
      },
      select: { id: true, expiresAt: true },
    });
    const accessToken = await this.jwt.signAsync(
      { sub: userId, sid: session.id },
      {
        secret: this.config.getOrThrow<string>('JWT_ACCESS_SECRET'),
        expiresIn: '15m',
        issuer: this.config.get<string>('JWT_ISSUER') ?? 'winna-api',
        audience: this.config.get<string>('JWT_AUDIENCE') ?? 'winna-clients',
      },
    );
    return { accessToken, refreshToken: rawRefreshToken, tokenType: 'Bearer', expiresIn: 900, session };
  }

  async verifyEmail(dto: VerifyCodeDto, userAgent?: string) {
    const user = await this.consumeCode(dto.email, 'EMAIL_VERIFICATION', dto.code);
    await this.prisma.user.update({
      where: { id: user.id },
      data: { status: 'ACTIVE', emailVerifiedAt: new Date() },
    });
    await this.notifications.create({
      recipientId: user.id,
      type: 'SYSTEM',
      title: 'Welcome to WINNA',
      body: 'Your email is verified and your account is now active.',
      resourceType: 'ACCOUNT',
      resourceId: 'email-verified',
    });
    const tokens = await this.createSessionTokens(user.id, userAgent);
    return { message: 'Email verified. Your WINNA account is ready.', ...tokens };
  }

  async resendVerification(dto: RequestResetDto) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { emailNormalized: email },
      select: { id: true, status: true },
    });
    if (user?.status === 'PENDING') await this.issueCode(user.id, email, 'EMAIL_VERIFICATION');
    return { message: 'If the account requires verification, a code will be sent.' };
  }

  async requestPasswordReset(dto: RequestResetDto) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { emailNormalized: email },
      select: { id: true, status: true },
    });
    if (user?.status === 'ACTIVE') await this.issueCode(user.id, email, 'PASSWORD_RESET');
    return { message: 'If an eligible account exists, password reset instructions will be sent.' };
  }

  async resetPassword(dto: ResetPasswordDto) {
    const user = await this.consumeCode(dto.email, 'PASSWORD_RESET', dto.code);
    if (Buffer.byteLength(dto.newPassword, 'utf8') > 72) {
      throw new BadRequestException('Password must not exceed 72 UTF-8 bytes.');
    }
    const passwordHash = await bcrypt.hash(dto.newPassword, 12);
    await this.prisma.$transaction(async (tx) => {
      await tx.user.update({ where: { id: user.id }, data: { passwordHash } });
      const revoked = await tx.session.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: new Date() },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: user.id,
          eventType: 'account.password.reset',
          outcome: 'SUCCESS',
          subjectId: user.id,
          metadata: { revokedSessions: revoked.count },
        },
      });
    });
    await this.notifications.create({
      recipientId: user.id,
      type: 'SYSTEM',
      title: 'Password changed',
      body: 'Your WINNA password was changed and existing sessions were signed out. If you did not make this change, contact support.',
      resourceType: 'SECURITY',
      resourceId: 'password-reset',
    });
    return { message: 'Password updated. Please sign in again.' };
  }

  async refresh(refreshToken: string) {
    if (!refreshToken || refreshToken.length < 40 || refreshToken.length > 200) {
      throw new UnauthorizedException('Invalid refresh token');
    }
    const oldHash = createHash('sha256').update(refreshToken).digest('hex');
    const session = await this.prisma.session.findFirst({
      where: { tokenHash: oldHash, revokedAt: null, expiresAt: { gt: new Date() } },
      select: { id: true, userId: true },
    });
    if (!session) throw new UnauthorizedException('Invalid or expired refresh token');

    const nextRaw = randomBytes(48).toString('base64url');
    const nextHash = createHash('sha256').update(nextRaw).digest('hex');
    const nextExpiry = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000);
    const changed = await this.prisma.session.updateMany({
      where: { id: session.id, tokenHash: oldHash, revokedAt: null, expiresAt: { gt: new Date() } },
      data: { tokenHash: nextHash, expiresAt: nextExpiry, lastUsedAt: new Date() },
    });
    if (changed.count !== 1) throw new UnauthorizedException('Refresh token has already been used');

    const accessToken = await this.jwt.signAsync(
      { sub: session.userId, sid: session.id },
      {
        secret: this.config.getOrThrow<string>('JWT_ACCESS_SECRET'),
        expiresIn: '15m',
        issuer: this.config.get<string>('JWT_ISSUER') ?? 'winna-api',
        audience: this.config.get<string>('JWT_AUDIENCE') ?? 'winna-clients',
      },
    );
    return { accessToken, refreshToken: nextRaw, tokenType: 'Bearer', expiresIn: 900 };
  }

  async logout(refreshToken: string) {
    if (!refreshToken || refreshToken.length < 40 || refreshToken.length > 200) {
      throw new UnauthorizedException('Invalid refresh token');
    }
    const tokenHash = createHash('sha256').update(refreshToken).digest('hex');
    const session = await this.prisma.session.findFirst({
      where: { tokenHash, revokedAt: null },
      select: { id: true, userId: true },
    });
    if (session) {
      await this.prisma.$transaction(async (tx) => {
        const revoked = await tx.session.updateMany({
          where: { id: session.id, revokedAt: null },
          data: { revokedAt: new Date() },
        });
        if (revoked.count === 1) {
          await tx.securityAuditEvent.create({
            data: {
              actorId: session.userId,
              eventType: 'account.session.revoked',
              outcome: 'SUCCESS',
              subjectId: session.id,
              metadata: { source: 'logout' },
            },
          });
        }
      });
    }
    return { message: 'Session revoked.' };
  }


  async listSessions(userId: string, currentSessionId: string) {
    const sessions = await this.prisma.session.findMany({
      where: { userId, revokedAt: null, expiresAt: { gt: new Date() } },
      orderBy: { lastUsedAt: 'desc' },
      select: { id: true, createdAt: true, lastUsedAt: true, expiresAt: true, userAgent: true },
    });
    return sessions.map((session) => ({
      ...session,
      isCurrent: session.id === currentSessionId,
    }));
  }

  async revokeSession(userId: string, sessionId: string, currentSessionId: string) {
    const changed = await this.prisma.session.updateMany({
      where: { id: sessionId, userId, revokedAt: null },
      data: { revokedAt: new Date() },
    });
    if (changed.count === 1) {
      await this.securityAudit.record({
        actorId: userId,
        eventType: 'account.session.revoked',
        outcome: 'SUCCESS',
        subjectId: sessionId,
        metadata: { source: 'security_center', wasCurrent: sessionId === currentSessionId },
      });
    }
    return { revoked: changed.count === 1 };
  }

  async revokeOtherSessions(userId: string, currentSessionId: string) {
    const result = await this.prisma.$transaction(async (tx) => {
      const revoked = await tx.session.updateMany({
        where: { userId, id: { not: currentSessionId }, revokedAt: null },
        data: { revokedAt: new Date() },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId,
          eventType: 'account.sessions.revoked',
          outcome: 'SUCCESS',
          subjectId: userId,
          metadata: { source: 'security_center', revokedSessions: revoked.count },
        },
      });
      return revoked.count;
    });
    return { revokedSessions: result };
  }

  async changePassword(userId: string, currentSessionId: string, dto: ChangePasswordDto) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { passwordHash: true },
    });
    if (!user?.passwordHash || !(await bcrypt.compare(dto.currentPassword, user.passwordHash))) {
      throw new UnauthorizedException('Current password is incorrect.');
    }
    if (dto.currentPassword === dto.newPassword) {
      throw new BadRequestException('Choose a password different from your current password.');
    }
    if (Buffer.byteLength(dto.newPassword, 'utf8') > 72) {
      throw new BadRequestException('Password must not exceed 72 UTF-8 bytes.');
    }
    const passwordHash = await bcrypt.hash(dto.newPassword, 12);
    await this.prisma.$transaction(async (tx) => {
      await tx.user.update({ where: { id: userId }, data: { passwordHash } });
      const revoked = await tx.session.updateMany({
        where: { userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId,
          eventType: 'account.password.changed',
          outcome: 'SUCCESS',
          subjectId: userId,
          metadata: { revokedSessions: revoked.count, changedFromSession: currentSessionId },
        },
      });
    });
    await this.notifications.create({
      recipientId: userId,
      type: 'SYSTEM',
      title: 'Password changed',
      body: 'Your WINNA password was changed. All signed-in devices have been signed out.',
      resourceType: 'SECURITY',
      resourceId: 'password-change',
    });
    return { message: 'Password changed. Sign in again with your new password.' };
  }

  async requestAccountDeletion(userId: string, dto: AccountDeletionPasswordDto) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { passwordHash: true, status: true, deletedAt: true },
    });
    if (!user?.passwordHash || !(await bcrypt.compare(dto.currentPassword, user.passwordHash))) {
      throw new UnauthorizedException('Current password is incorrect.');
    }
    if (user.status !== 'ACTIVE' || user.deletedAt) {
      throw new BadRequestException('Only active accounts can request deletion.');
    }
    const existing = await this.prisma.accountDeletionRequest.findUnique({
      where: { userId },
      select: { status: true },
    });
    if (existing?.status === 'PENDING') {
      throw new BadRequestException('An account deletion request is already pending.');
    }
    const requestedAt = new Date();
    const scheduledFor = new Date(requestedAt.getTime() + 30 * 24 * 60 * 60 * 1000);
    const deletion = await this.prisma.$transaction(async (tx) => {
      const request = await tx.accountDeletionRequest.upsert({
        where: { userId },
        create: { userId, status: 'PENDING', requestedAt, scheduledFor },
        update: { status: 'PENDING', requestedAt, scheduledFor, canceledAt: null, completedAt: null },
        select: { status: true, requestedAt: true, scheduledFor: true },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId,
          eventType: 'account.deletion.requested',
          outcome: 'SUCCESS',
          subjectId: userId,
          metadata: { gracePeriodDays: 30 },
        },
      });
      return request;
    });
    const deletionJobs = [
      { name: 'account-deletion-reminder-7d', at: new Date(scheduledFor.getTime() - 7 * 24 * 60 * 60 * 1000) },
      { name: 'account-deletion-reminder-1d', at: new Date(scheduledFor.getTime() - 24 * 60 * 60 * 1000) },
      { name: 'finalize-account-deletion', at: scheduledFor },
    ];
    for (const item of deletionJobs) {
      await this.accountDeletionQueue.add(
        item.name,
        { userId },
        {
          jobId: `${item.name}-${userId}`,
          delay: Math.max(0, item.at.getTime() - Date.now()),
          attempts: 5,
          backoff: { type: 'exponential', delay: 60_000 },
          removeOnComplete: 1000,
          removeOnFail: false,
        },
      );
    }
    return { ...deletion, message: 'Your account is scheduled for deactivation in 30 days. You can cancel before that date.' };
  }

  async cancelAccountDeletion(userId: string, dto: AccountDeletionPasswordDto) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { passwordHash: true },
    });
    if (!user?.passwordHash || !(await bcrypt.compare(dto.currentPassword, user.passwordHash))) {
      throw new UnauthorizedException('Current password is incorrect.');
    }
    const result = await this.prisma.$transaction(async (tx) => {
      const changed = await tx.accountDeletionRequest.updateMany({
        where: { userId, status: 'PENDING', scheduledFor: { gt: new Date() } },
        data: { status: 'CANCELED', canceledAt: new Date() },
      });
      if (changed.count === 1) {
        await tx.securityAuditEvent.create({
          data: {
            actorId: userId,
            eventType: 'account.deletion.canceled',
            outcome: 'SUCCESS',
            subjectId: userId,
            metadata: {},
          },
        });
      }
      return changed.count === 1;
    });
    if (!result) throw new BadRequestException('No active account deletion request can be canceled.');
    for (const jobName of [
      'account-deletion-reminder-7d',
      'account-deletion-reminder-1d',
      'finalize-account-deletion',
    ]) {
      const scheduledJob = await this.accountDeletionQueue.getJob(`${jobName}-${userId}`);
      if (scheduledJob) {
        try {
          await scheduledJob.remove();
        } catch {
          // The processor checks the persisted request status before sending reminders or finalizing.
        }
      }
    }
    return { canceled: true, message: 'Your account deletion request has been canceled.' };
  }

  async login(dto: LoginDto, userAgent?: string) {
    const email = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { emailNormalized: email },
      select: { id: true, passwordHash: true, status: true, deletedAt: true },
    });
    if (!user?.passwordHash) {
      this.securityMetrics.recordSecurityEvent('auth_login_failure', 'unknown_account');
      await this.securityAudit.record({ eventType: 'auth.login.failure', outcome: 'DENIED', reason: 'unknown_account' });
      throw new UnauthorizedException('Invalid email or password');
    }
    const matches = await bcrypt.compare(dto.password, user.passwordHash);
    if (!matches) {
      this.securityMetrics.recordSecurityEvent('auth_login_failure', 'invalid_password');
      await this.securityAudit.record({ eventType: 'auth.login.failure', outcome: 'DENIED', reason: 'invalid_password', subjectId: user.id });
      throw new UnauthorizedException('Invalid email or password');
    }
    if (user.status !== 'ACTIVE' || user.deletedAt) {
      this.securityMetrics.recordSecurityEvent('auth_login_failure', 'inactive_account');
      await this.securityAudit.record({ eventType: 'auth.login.failure', outcome: 'DENIED', reason: 'inactive_account', subjectId: user.id });
      throw new UnauthorizedException('Account is not active. Complete verification or contact support.');
    }

    return this.createSessionTokens(user.id, userAgent);
  }
}