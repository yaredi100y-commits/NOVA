import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Put,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreateCommentDto } from './dto/create-comment.dto';
import { SetReactionDto } from './dto/set-reaction.dto';
import { EngagementService } from './engagement.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller()
@UseGuards(JwtAuthGuard)
export class EngagementController {
  constructor(private readonly engagement: EngagementService) {}

  @Get('saved-content')
  listSavedContent(@Req() req: AuthenticatedRequest) {
    return this.engagement.listSavedContent(req.user.sub);
  }

  @Put('content/:contentId/save')
  saveContent(@Req() req: AuthenticatedRequest, @Param('contentId', ParseUUIDPipe) contentId: string) {
    return this.engagement.saveContent(req.user.sub, contentId);
  }

  @Delete('content/:contentId/save')
  removeSavedContent(@Req() req: AuthenticatedRequest, @Param('contentId', ParseUUIDPipe) contentId: string) {
    return this.engagement.removeSavedContent(req.user.sub, contentId);
  }

  @Post('content/:contentId/share')
  recordContentShare(@Req() req: AuthenticatedRequest, @Param('contentId', ParseUUIDPipe) contentId: string) {
    return this.engagement.recordContentShare(req.user.sub, contentId);
  }

  @Get('content/:contentId/engagement')
  getEngagement(@Req() req: AuthenticatedRequest, @Param('contentId', ParseUUIDPipe) contentId: string) {
    return this.engagement.getEngagement(req.user.sub, contentId);
  }

  @Get('comments/:commentId/context')
  getCommentContext(
    @Req() req: AuthenticatedRequest,
    @Param('commentId', ParseUUIDPipe) commentId: string,
  ) {
    return this.engagement.getCommentContext(req.user.sub, commentId);
  }

  @Get('content/:contentId/comments')
  listComments(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
  ) {
    return this.engagement.listComments(req.user.sub, contentId, cursor, limit);
  }

  @Post('content/:contentId/comments')
  createComment(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
    @Body() body: CreateCommentDto,
  ) {
    return this.engagement.createComment(req.user.sub, contentId, body);
  }

  @Post('comments/:commentId/replies')
  reply(
    @Req() req: AuthenticatedRequest,
    @Param('commentId', ParseUUIDPipe) commentId: string,
    @Body() body: CreateCommentDto,
  ) {
    return this.engagement.reply(req.user.sub, commentId, body);
  }

  @Patch('comments/:commentId')
  updateComment(
    @Req() req: AuthenticatedRequest,
    @Param('commentId', ParseUUIDPipe) commentId: string,
    @Body() body: CreateCommentDto,
  ) {
    return this.engagement.updateComment(req.user.sub, commentId, body);
  }

  @Delete('comments/:commentId')
  deleteComment(@Req() req: AuthenticatedRequest, @Param('commentId', ParseUUIDPipe) commentId: string) {
    return this.engagement.deleteComment(req.user.sub, commentId);
  }

  @Put('content/:contentId/reaction')
  setContentReaction(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
    @Body() body: SetReactionDto,
  ) {
    return this.engagement.setContentReaction(req.user.sub, contentId, body.type);
  }

  @Delete('content/:contentId/reaction')
  removeContentReaction(@Req() req: AuthenticatedRequest, @Param('contentId', ParseUUIDPipe) contentId: string) {
    return this.engagement.removeContentReaction(req.user.sub, contentId);
  }

  @Put('comments/:commentId/reaction')
  setCommentReaction(
    @Req() req: AuthenticatedRequest,
    @Param('commentId', ParseUUIDPipe) commentId: string,
    @Body() body: SetReactionDto,
  ) {
    return this.engagement.setCommentReaction(req.user.sub, commentId, body.type);
  }

  @Delete('comments/:commentId/reaction')
  removeCommentReaction(@Req() req: AuthenticatedRequest, @Param('commentId', ParseUUIDPipe) commentId: string) {
    return this.engagement.removeCommentReaction(req.user.sub, commentId);
  }
}
