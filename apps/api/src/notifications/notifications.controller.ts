import {
  Body, Controller, Delete, Get, Param, ParseUUIDPipe, Patch, Post, Req, Sse, UseGuards,
} from '@nestjs/common';
import { Observable } from 'rxjs';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { CreateAnnouncementDto } from './dto/create-announcement.dto';
import { UpdateNotificationPreferencesDto } from './dto/update-notification-preferences.dto';
import { NotificationsService } from './notifications.service';
import { FcmService } from './fcm.service';
import { RegisterPushTokenDto } from './dto/register-push-token.dto';
import { UnregisterPushTokenDto } from './dto/unregister-push-token.dto';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('notifications')
@UseGuards(JwtAuthGuard)
export class NotificationsController {
  constructor(
    private readonly notifications: NotificationsService,
    private readonly fcm: FcmService,
  ) {}

  @Post('system-announcements')
  @UseGuards(RolesGuard)
  @Roles('ADMIN', 'SUPER_ADMIN')
  broadcastSystemAnnouncement(@Body() dto: CreateAnnouncementDto) {
    return this.notifications.broadcastSystemAnnouncement(dto);
  }

  @Get('preferences')
  getPreferences(@Req() req: AuthenticatedRequest) {
    return this.notifications.getPreferences(req.user.sub);
  }

  @Patch('preferences')
  updatePreferences(
    @Req() req: AuthenticatedRequest,
    @Body() dto: UpdateNotificationPreferencesDto,
  ) {
    return this.notifications.updatePreferences(req.user.sub, dto);
  }

  @Post('devices')
  registerDevice(@Req() req: AuthenticatedRequest, @Body() dto: RegisterPushTokenDto) {
    return this.fcm.registerDevice(req.user.sub, dto.token, dto.platform);
  }

  @Delete('devices')
  unregisterDevice(@Req() req: AuthenticatedRequest, @Body() dto: UnregisterPushTokenDto) {
    return this.fcm.unregisterDevice(req.user.sub, dto.token);
  }

  @Get()
  list(@Req() req: AuthenticatedRequest) {
    return this.notifications.list(req.user.sub);
  }

  @Get('unread-count')
  unreadCount(@Req() req: AuthenticatedRequest) {
    return this.notifications.unreadCount(req.user.sub);
  }

  @Sse('stream')
  stream(@Req() req: AuthenticatedRequest): Observable<import('@nestjs/common').MessageEvent> {
    return this.notifications.stream(req.user.sub);
  }

  @Patch('read-all')
  markAllRead(@Req() req: AuthenticatedRequest) {
    return this.notifications.markAllRead(req.user.sub);
  }

  @Patch(':notificationId/read')
  markRead(
    @Req() req: AuthenticatedRequest,
    @Param('notificationId', ParseUUIDPipe) notificationId: string,
  ) {
    return this.notifications.markRead(req.user.sub, notificationId);
  }
}
