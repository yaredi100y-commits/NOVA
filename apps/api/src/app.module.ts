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

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      validate: (config: Record<string, unknown>) => {
        if (config.NODE_ENV === 'production') {
          const jwtSecret = String(config.JWT_ACCESS_SECRET ?? '');
          const otpSecret = String(config.OTP_HASH_SECRET ?? '');
          const emailKey = String(config.EMAIL_QUEUE_ENCRYPTION_KEY ?? '');
          if (Buffer.byteLength(jwtSecret, 'utf8') < 32) {
            throw new Error('JWT_ACCESS_SECRET must contain at least 32 bytes in production');
          }
          if (Buffer.byteLength(otpSecret, 'utf8') < 32) {
            throw new Error('OTP_HASH_SECRET must contain at least 32 bytes in production');
          }
          const decodedEmailKey = Buffer.from(emailKey, 'base64');
          if (
            decodedEmailKey.length !== 32 ||
            decodedEmailKey.toString('base64').replace(/=+$/, '') !== emailKey.replace(/=+$/, '')
          ) {
            throw new Error('EMAIL_QUEUE_ENCRYPTION_KEY must be a base64-encoded 32-byte key in production');
          }
          if (new Set([jwtSecret, otpSecret, emailKey]).size !== 3) {
            throw new Error('JWT, OTP and email queue encryption secrets must be different');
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
  ],
})
export class AppModule {}