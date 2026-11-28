import { Controller, Delete, Get, Param, ParseUUIDPipe, Post, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { FollowRequestsService } from './follow-requests.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('users')
@UseGuards(JwtAuthGuard)
export class FollowRequestsController {
  constructor(private readonly requests: FollowRequestsService) {}

  @Post(':userId/follow')
  follow(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string) {
    return this.requests.follow(req.user.sub, userId);
  }

  @Delete(':userId/follow')
  unfollow(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string) {
    return this.requests.unfollow(req.user.sub, userId);
  }

  @Get(':userId/followers')
  followers(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string) {
    return this.requests.listFollowers(req.user.sub, userId);
  }

  @Get(':userId/following')
  following(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string) {
    return this.requests.listFollowing(req.user.sub, userId);
  }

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