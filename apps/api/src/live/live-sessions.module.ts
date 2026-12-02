import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { LiveSessionsController } from './live-sessions.controller';
import { LiveSessionsService } from './live-sessions.service';
import { LiveKitWebhookController } from './livekit-webhook.controller';

@Module({
  imports: [AuthModule],
  controllers: [LiveSessionsController, LiveKitWebhookController],
  providers: [LiveSessionsService],
  exports: [LiveSessionsService],
})
export class LiveSessionsModule {}
