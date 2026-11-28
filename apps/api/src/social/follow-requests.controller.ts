import { Controller, Get, Param, ParseUUIDPipe, Post, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { FollowRequestsService } from './follow-requests.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('users')
@UseGuards(JwtAuthGuard)
export class FollowRequestsController {
  constructor(private readonly requests: FollowRequestsService) {}

  @Post(':userId/follow-requests')
  create(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string) {
    return this.requests.create(req.user.sub, userId);
  }

  @Get('me/follow-requests')
  inbox(@Req() req: AuthenticatedRequest) {
    return this.requests.inbox(req.user.sub);
  }

  @Post('me/follow-requests/:requestId/accept')
  accept(@Req() req: AuthenticatedRequest, @Param('requestId', ParseUUIDPipe) requestId: string) {
    return this.requests.respond(req.user.sub, requestId, true);
  }

  @Post('me/follow-requests/:requestId/decline')
  decline(@Req() req: AuthenticatedRequest, @Param('requestId', ParseUUIDPipe) requestId: string) {
    return this.requests.respond(req.user.sub, requestId, false);
  }
}