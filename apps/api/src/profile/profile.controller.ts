import { Body, Controller, Get, Param, Patch, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { ProfileService } from './profile.service';
import { FollowRequestsService } from '../social/follow-requests.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('users/me/profile')
@UseGuards(JwtAuthGuard)
export class ProfileController {
  constructor(private readonly profiles: ProfileService, private readonly followRequests: FollowRequestsService) {}

  @Get()
  getMyProfile(@Req() request: AuthenticatedRequest) {
    return this.profiles.getMyProfile(request.user.sub);
  }

  @Get(':username')
  getPublicProfile(@Req() request: AuthenticatedRequest, @Param('username') username: string) {
    return this.profiles.getVisibleProfile(username, request.user.sub, this.followRequests);
  }

  @Patch()
  updateMyProfile(
    @Req() request: AuthenticatedRequest,
    @Body() dto: UpdateProfileDto,
  ) {
    return this.profiles.updateMyProfile(request.user.sub, dto);
  }
}
