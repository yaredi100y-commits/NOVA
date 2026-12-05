import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Put,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { MediaPurpose } from '@prisma/client';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { SetProfileImageDto } from './dto/set-profile-image.dto';
import { UpdatePersonalDetailsDto } from './dto/update-personal-details.dto';
import { ProfileService } from './profile.service';
import { AccountPermissionsService } from './account-permissions.service';
import { FollowRequestsService } from '../social/follow-requests.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('users/me/profile')
@UseGuards(JwtAuthGuard)
export class ProfileController {
  constructor(
    private readonly profiles: ProfileService,
    private readonly followRequests: FollowRequestsService,
    private readonly permissions: AccountPermissionsService,
  ) {}

  @Get()
  getMyProfile(@Req() request: AuthenticatedRequest) {
    return this.profiles.getMyProfile(request.user.sub);
  }

  @Get('personal-details')
  getMyPersonalDetails(@Req() request: AuthenticatedRequest) {
    return this.profiles.getMyPersonalDetails(request.user.sub);
  }

  @Patch('personal-details')
  updateMyPersonalDetails(
    @Req() request: AuthenticatedRequest,
    @Body() dto: UpdatePersonalDetailsDto,
  ) {
    return this.profiles.updateMyPersonalDetails(request.user.sub, dto);
  }

  @Get('permissions')
  getMyPermissions(@Req() request: AuthenticatedRequest) {
    return this.permissions.getMyPermissions(request.user.sub);
  }

  @Get('stats')
  getMyStats(@Req() request: AuthenticatedRequest) {
    return this.profiles.getMyStats(request.user.sub);
  }

  @Get('search')
  searchProfiles(@Req() request: AuthenticatedRequest, @Query('q') query = '') {
    return this.profiles.searchProfiles(query, request.user.sub);
  }

  @Get(':username/stats')
  getPublicStats(@Req() request: AuthenticatedRequest, @Param('username') username: string) {
    return this.profiles.getVisibleStats(username, request.user.sub, this.followRequests);
  }

  @Get(':username')
  getPublicProfile(@Req() request: AuthenticatedRequest, @Param('username') username: string) {
    return this.profiles.getVisibleProfile(username, request.user.sub, this.followRequests);
  }

  @Patch()
  updateMyProfile(@Req() request: AuthenticatedRequest, @Body() dto: UpdateProfileDto) {
    return this.profiles.updateMyProfile(request.user.sub, dto);
  }

  @Put('avatar')
  setAvatar(@Req() request: AuthenticatedRequest, @Body() dto: SetProfileImageDto) {
    return this.profiles.setProfileImage(request.user.sub, MediaPurpose.AVATAR, dto.assetId);
  }

  @Delete('avatar')
  clearAvatar(@Req() request: AuthenticatedRequest) {
    return this.profiles.clearProfileImage(request.user.sub, MediaPurpose.AVATAR);
  }

  @Put('cover')
  setCover(@Req() request: AuthenticatedRequest, @Body() dto: SetProfileImageDto) {
    return this.profiles.setProfileImage(request.user.sub, MediaPurpose.COVER, dto.assetId);
  }

  @Delete('cover')
  clearCover(@Req() request: AuthenticatedRequest) {
    return this.profiles.clearProfileImage(request.user.sub, MediaPurpose.COVER);
  }
}
