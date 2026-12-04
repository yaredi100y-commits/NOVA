import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { FollowRequestsModule } from '../social/follow-requests.module';
import { MediaModule } from '../media/media.module';
import { ProfileController } from './profile.controller';
import { ProfileService } from './profile.service';
import { AccountPermissionsService } from './account-permissions.service';

@Module({
  imports: [AuthModule, FollowRequestsModule, MediaModule],
  controllers: [ProfileController],
  providers: [ProfileService, AccountPermissionsService],
})
export class ProfileModule {}
