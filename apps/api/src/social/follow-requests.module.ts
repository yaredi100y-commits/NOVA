import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { FollowRequestsController } from './follow-requests.controller';
import { FollowRequestsService } from './follow-requests.service';
import { NotificationsModule } from '../notifications/notifications.module';

@Module({ imports: [AuthModule, NotificationsModule], controllers: [FollowRequestsController], providers: [FollowRequestsService], exports: [FollowRequestsService] })
export class FollowRequestsModule {}