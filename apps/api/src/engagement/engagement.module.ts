import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { ContentModule } from '../content/content.module';
import { EngagementController } from './engagement.controller';
import { EngagementService } from './engagement.service';

@Module({
  imports: [AuthModule, ContentModule],
  controllers: [EngagementController],
  providers: [EngagementService],
})
export class EngagementModule {}
