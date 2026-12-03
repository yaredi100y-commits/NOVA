import { Controller, Delete, Get, Header, Param, ParseUUIDPipe, Post, Body, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreateStoryDto } from './dto/create-story.dto';
import { StoriesService } from './stories.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('stories')
@UseGuards(JwtAuthGuard)
export class StoriesController {
  constructor(private readonly stories: StoriesService) {}

  @Post()
  create(@Req() req: AuthenticatedRequest, @Body() dto: CreateStoryDto) {
    return this.stories.create(req.user.sub, dto);
  }

  @Get('feed')
  feed(@Req() req: AuthenticatedRequest) {
    return this.stories.feed(req.user.sub);
  }

  @Get('me')
  mine(@Req() req: AuthenticatedRequest) {
    return this.stories.mine(req.user.sub);
  }

  @Get(':storyId/playback')
  @Header('Cache-Control', 'private, no-store')
  playback(@Req() req: AuthenticatedRequest, @Param('storyId', ParseUUIDPipe) storyId: string) {
    return this.stories.createPlaybackAuthorization(req.user.sub, storyId);
  }

  @Get(':storyId/views')
  viewers(@Req() req: AuthenticatedRequest, @Param('storyId', ParseUUIDPipe) storyId: string) {
    return this.stories.viewers(req.user.sub, storyId);
  }

  @Post(':storyId/view')
  markViewed(@Req() req: AuthenticatedRequest, @Param('storyId', ParseUUIDPipe) storyId: string) {
    return this.stories.markViewed(req.user.sub, storyId);
  }

  @Delete(':storyId')
  remove(@Req() req: AuthenticatedRequest, @Param('storyId', ParseUUIDPipe) storyId: string) {
    return this.stories.remove(req.user.sub, storyId);
  }
}
