import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { FollowRequestsModule } from '../social/follow-requests.module';
import { MediaModule } from '../media/media.module';
import { ContentController } from './content.controller';
import { PublicContentController } from './public-content.controller';
import { ContentService } from './content.service';

@Module({
  imports: [AuthModule, FollowRequestsModule, MediaModule],
  controllers: [ContentController, PublicContentController],
  providers: [ContentService],
  exports: [ContentService],
})
export class ContentModule {}
