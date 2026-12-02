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
    ConfigModule.forRoot({ isGlobal: true }),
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