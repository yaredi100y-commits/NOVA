import { Body, Controller, Get, Post, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { LiveSessionsService } from './live-sessions.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('live')
@UseGuards(JwtAuthGuard)
export class LiveSessionsController {
  constructor(private readonly live: LiveSessionsService) {}

  @Post('start')
  start(@Req() req: AuthenticatedRequest, @Body() body: { title?: string }) {
    return this.live.start(req.user.sub, body?.title);
  }

  @Post('end')
  end(@Req() req: AuthenticatedRequest) {
    return this.live.end(req.user.sub);
  }

  @Get('active')
  active() {
    return this.live.active();
  }

  @Get('status')
  status(@Req() req: AuthenticatedRequest) {
    return this.live.status(req.user.sub);
  }
}
