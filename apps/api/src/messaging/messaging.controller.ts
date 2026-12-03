import {
  Body, Controller, Get, Header, Param, ParseUUIDPipe, Patch, Post, Req, UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { MessagingService } from './messaging.service';
import { SendMessageDto } from './dto/send-message.dto';
import { StartConversationDto } from './dto/start-conversation.dto';
import { CreateGroupConversationDto } from './dto/create-group-conversation.dto';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('messages')
@UseGuards(JwtAuthGuard)
export class MessagingController {
  constructor(private readonly messaging: MessagingService) {}


  @Post('presence/heartbeat')
  heartbeat(@Req() req: AuthenticatedRequest) {
    return this.messaging.heartbeat(req.user.sub);
  }

  @Post('presence/offline')
  goOffline(@Req() req: AuthenticatedRequest) {
    return this.messaging.goOffline(req.user.sub);
  }

  @Post('conversations/:conversationId/typing')
  setTyping(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { isTyping?: boolean },
  ) {
    return this.messaging.setTyping(req.user.sub, conversationId, body.isTyping === true);
  }

  @Get('conversations/:conversationId/presence')
  getPresence(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
  ) {
    return this.messaging.getConversationPresence(req.user.sub, conversationId);
  }

  @Get('conversations')
  listConversations(@Req() req: AuthenticatedRequest) {
    return this.messaging.listConversations(req.user.sub);
  }

  @Post('conversations')
  startConversation(
    @Req() req: AuthenticatedRequest,
    @Body() dto: StartConversationDto,
  ) {
    return this.messaging.startConversation(req.user.sub, dto.username);
  }

  @Post('groups')
  createGroup(
    @Req() req: AuthenticatedRequest,
    @Body() dto: CreateGroupConversationDto,
  ) {
    return this.messaging.createGroupConversation(req.user.sub, dto.title, dto.usernames);
  }

  @Patch('groups/:conversationId')
  renameGroup(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { title: string },
  ) {
    return this.messaging.renameGroup(req.user.sub, conversationId, body.title ?? '');
  }

  @Patch('groups/:conversationId/settings')
  updateGroupSettings(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { membersCanSendMessages: boolean; membersCanAddMembers: boolean },
  ) {
    return this.messaging.updateGroupSettings(
      req.user.sub, conversationId,
      body.membersCanSendMessages, body.membersCanAddMembers,
    );
  }

  @Post('groups/:conversationId/members')
  addGroupMembers(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { usernames: string[] },
  ) {
    return this.messaging.addGroupMembers(req.user.sub, conversationId, body.usernames ?? []);
  }

  @Post('groups/:conversationId/members/remove')
  removeGroupMember(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { username: string },
  ) {
    return this.messaging.removeGroupMember(req.user.sub, conversationId, body.username ?? '');
  }

  @Patch('groups/:conversationId/admin')
  setGroupAdmin(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { username: string; isAdmin: boolean },
  ) {
    return this.messaging.setGroupAdmin(req.user.sub, conversationId, body.username ?? '', body.isAdmin === true);
  }

  @Post('groups/:conversationId/leave')
  leaveGroup(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
  ) {
    return this.messaging.leaveGroup(req.user.sub, conversationId);
  }

  @Post('groups/:conversationId/transfer-admin')
  transferGroupAdmin(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() body: { username: string },
  ) {
    return this.messaging.transferGroupAdmin(req.user.sub, conversationId, body.username ?? '');
  }

  @Get('attachments/:attachmentId/playback')
  @Header('Cache-Control', 'private, no-store')
  attachmentPlayback(
    @Req() req: AuthenticatedRequest,
    @Param('attachmentId', ParseUUIDPipe) attachmentId: string,
  ) {
    return this.messaging.createAttachmentPlaybackAuthorization(req.user.sub, attachmentId);
  }

  @Get('conversations/:conversationId')
  listMessages(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
  ) {
    return this.messaging.listMessages(req.user.sub, conversationId);
  }

  @Post('conversations/:conversationId')
  sendMessage(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
    @Body() dto: SendMessageDto,
  ) {
    return this.messaging.sendMessage(req.user.sub, conversationId, dto.body, dto.attachmentAssetIds ?? []);
  }

  @Patch('conversations/:conversationId/read')
  markRead(
    @Req() req: AuthenticatedRequest,
    @Param('conversationId', ParseUUIDPipe) conversationId: string,
  ) {
    return this.messaging.markRead(req.user.sub, conversationId);
  }
}
