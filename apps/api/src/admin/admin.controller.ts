import {
  Body, Controller, Delete, Get, Param, ParseUUIDPipe, Post, Query, Req, UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { ChangeUserRoleDto } from './dto/change-user-role.dto';
import { ChangeAccountStatusDto } from './dto/change-account-status.dto';
import { ListUsersDto } from './dto/list-users.dto';
import { AdminService } from './admin.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('admin')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('PLATFORM_OWNER')
export class AdminController {
  constructor(private readonly admin: AdminService) {}

  @Get('dashboard/overview')
  dashboardOverview() { return this.admin.getDashboardOverview(); }

  @Get('dashboard/users')
  userStatistics() { return this.admin.getUserStatistics(); }

  @Get('dashboard/content')
  contentStatistics() { return this.admin.getContentStatistics(); }

  @Get('dashboard/moderation')
  moderationStatistics() { return this.admin.getModerationStatistics(); }

  @Get('users')
  listUsers(@Query() query: ListUsersDto) { return this.admin.listUsers(query); }

  @Post('users/:userId/status')
  changeAccountStatus(
    @Req() req: AuthenticatedRequest,
    @Param('userId', ParseUUIDPipe) userId: string,
    @Body() body: ChangeAccountStatusDto,
  ) {
    return this.admin.changeAccountStatus(req.user.sub, userId, body.status);
  }

  @Get('roles')
  listRoles() { return this.admin.listRoles(); }

  @Get('users/:userId/roles')
  getUserRoles(@Param('userId', ParseUUIDPipe) userId: string) { return this.admin.getUserRoles(userId); }

  @Post('users/:userId/roles')
  assignRole(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string, @Body() body: ChangeUserRoleDto) {
    return this.admin.assignRole(req.user.sub, userId, body.roleCode);
  }

  @Delete('users/:userId/roles')
  revokeRole(@Req() req: AuthenticatedRequest, @Param('userId', ParseUUIDPipe) userId: string, @Body() body: ChangeUserRoleDto) {
    return this.admin.revokeRole(req.user.sub, userId, body.roleCode);
  }
}
