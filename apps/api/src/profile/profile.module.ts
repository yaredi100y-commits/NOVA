import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { FollowRequestsModule } from '../social/follow-requests.module';
import { ProfileController } from './profile.controller';
import { ProfileService } from './profile.service';

@Module({
  imports: [AuthModule, FollowRequestsModule],
  controllers: [ProfileController],
  providers: [ProfileService],
})
export class ProfileModule {}
