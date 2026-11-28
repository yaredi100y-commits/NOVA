import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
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

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    PrismaModule,
    AuthModule,
    HealthModule,
    ProfileModule,
    FollowRequestsModule,
    NotificationsModule,
    ModerationModule,
    ContentModule,
    EngagementModule,
    MediaModule,
  ],
})
export class AppModule {}