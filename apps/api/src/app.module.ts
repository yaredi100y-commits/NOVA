import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { BullModule } from '@nestjs/bullmq';
import { AuthModule } from './auth/auth.module';
import { HealthModule } from './health/health.module';
import { PrismaModule } from './prisma/prisma.module';
import { ProfileModule } from './profile/profile.module';
import { FollowRequestsModule } from './social/follow-requests.module';
import { NotificationsModule } from './notifications/notifications.module';
import { ModerationModule } from './moderation/moderation.module';
import { ContentModule } from './content/content.module';
import { EngagementModule } from './engagement/engagement.module';
import { MediaModule } from './media/media.module';
import { SecurityModule } from './security/security.module';
import { AdminModule } from './admin/admin.module';
import { AdvertisingModule } from './advertising/advertising.module';
import { MessagingModule } from './messaging/messaging.module';
import { PlaylistsModule } from './playlists/playlists.module';
import { StoriesModule } from './stories/stories.module';
import { LiveSessionsModule } from './live/live-sessions.module';
import { WalletModule } from './wallet/wallet.module';
import { SupportModule } from './support/support.module';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      validate: (config: Record<string, unknown>) => {
        if (config.NODE_ENV === 'production') {
          const jwtSecret = String(config.JWT_ACCESS_SECRET ?? '');
          const otpSecret = String(config.OTP_HASH_SECRET ?? '');
          const emailKey = String(config.EMAIL_QUEUE_ENCRYPTION_KEY ?? '');
          const rejectPlaceholder = (value: string) =>
            value.length < 32 ||
            value.startsWith('replace-with-') ||
            value.startsWith('local-only-');
          if (rejectPlaceholder(jwtSecret)) {
            throw new Error('JWT_ACCESS_SECRET must be a unique random secret of at least 32 bytes in production');
          }
          if (rejectPlaceholder(otpSecret)) {
            throw new Error('OTP_HASH_SECRET must be a unique random secret of at least 32 bytes in production');
          }
          const decodedEmailKey = Buffer.from(emailKey, 'base64');
          if (
            decodedEmailKey.length !== 32 ||
            decodedEmailKey.toString('base64').replace(/=+$/, '') !== emailKey.replace(/=+$/, '') ||
            emailKey === 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='
          ) {
            throw new Error('EMAIL_QUEUE_ENCRYPTION_KEY must be a unique base64-encoded 32-byte key in production');
          }
          if (new Set([jwtSecret, otpSecret, emailKey]).size !== 3) {
            throw new Error('JWT, OTP and email queue encryption secrets must be different');
          }

          const databaseUrl = String(config.DATABASE_URL ?? '');
          let database: URL;
          try {
            database = new URL(databaseUrl);
          } catch {
            throw new Error('DATABASE_URL must be a valid PostgreSQL URL in production');
          }
          if (
            !databaseUrl.startsWith('postgresql://') ||
            !database.password ||
            database.password === 'winna_dev_only' ||
            !['require', 'verify-ca', 'verify-full'].includes(database.searchParams.get('sslmode') ?? '')
          ) {
            throw new Error('Production DATABASE_URL must use a unique password and require TLS');
          }

          const redisUrl = String(config.REDIS_URL ?? '');
          let redis: URL;
          try {
            redis = new URL(redisUrl);
          } catch {
            throw new Error('REDIS_URL must be a valid URL in production');
          }
          if (redis.protocol !== 'rediss:' || !redis.password) {
            throw new Error('Production REDIS_URL must use TLS and password authentication');
          }
          const origins = String(config.CORS_ORIGIN ?? '').split(',').map((origin) => origin.trim());
          if (origins.length === 0 || origins.some((origin) => !origin || origin === '*')) {
            throw new Error('Production CORS_ORIGIN must list explicit trusted origins');
          }

          const smtpHost = String(config.SMTP_HOST ?? '').trim();
          const smtpFrom = String(config.SMTP_FROM ?? '').trim();
          const smtpPort = Number(config.SMTP_PORT ?? 587);
          const smtpSecure = String(config.SMTP_SECURE ?? 'false') === 'true';
          if (!smtpHost || !smtpFrom || ![465, 587].includes(smtpPort)) {
            throw new Error('Production SMTP_HOST, SMTP_FROM and SMTP_PORT (465 or 587) are required');
          }
          if ((smtpPort === 465) !== smtpSecure) {
            throw new Error('Production SMTP port 465 requires SMTP_SECURE=true; port 587 requires SMTP_SECURE=false with mandatory STARTTLS');
          }
          const smtpUser = String(config.SMTP_USER ?? '').trim();
          const smtpPassword = String(config.SMTP_PASSWORD ?? '');
          if (Boolean(smtpUser) !== Boolean(smtpPassword)) {
            throw new Error('SMTP_USER and SMTP_PASSWORD must either both be configured or both be empty');
          }
        }
        return config;
      },
    }),
    BullModule.forRootAsync({
      inject: [ConfigService],
      useFactory: (config: ConfigService) => {
        const redisUrl = new URL(config.get<string>('REDIS_URL') ?? 'redis://localhost:6379');
        return {
          connection: {
            host: redisUrl.hostname,
            port: Number(redisUrl.port || 6379),
            username: redisUrl.username || undefined,
            password: redisUrl.password || undefined,
            db: redisUrl.pathname.length > 1 ? Number(redisUrl.pathname.slice(1)) : 0,
            tls: redisUrl.protocol === 'rediss:' ? {} : undefined,
          },
        };
      },
    }),
    PrismaModule,
    SecurityModule,
    AuthModule,
    HealthModule,
    ProfileModule,
    FollowRequestsModule,
    NotificationsModule,
    ModerationModule,
    ContentModule,
    EngagementModule,
    MediaModule,
    AdminModule,
    AdvertisingModule,
    MessagingModule,
    PlaylistsModule,
    StoriesModule,
    LiveSessionsModule,
    WalletModule,
    SupportModule,
  ],
})
export class AppModule {}