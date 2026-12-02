import {
  BadRequestException,
  Controller,
  Headers,
  HttpCode,
  Post,
  Req,
} from '@nestjs/common';
import type { Request } from 'express';
import { LiveSessionsService } from './live-sessions.service';

type LiveKitWebhookRequest = Request & { rawBody?: Buffer };

@Controller('live/webhooks')
export class LiveKitWebhookController {
  constructor(private readonly live: LiveSessionsService) {}

  @Post('livekit')
  @HttpCode(200)
  handle(
    @Req() request: LiveKitWebhookRequest,
    @Headers('authorization') authorization?: string,
  ) {
    const rawBody = request.rawBody?.toString('utf8');
    if (!rawBody) {
      throw new BadRequestException('LiveKit webhook body is missing');
    }
    return this.live.handleWebhook(rawBody, authorization);
  }
}
