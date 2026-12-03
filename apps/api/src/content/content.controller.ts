import {
  Body,
  Controller,
  Delete,
  Get,
  Header,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ContentType } from '@prisma/client';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreateContentDto } from './dto/create-content.dto';
import { UpdateContentDto } from './dto/update-content.dto';
import { RecordContentViewDto } from './dto/record-content-view.dto';
import { ContentService } from './content.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('content')
@UseGuards(JwtAuthGuard)
export class ContentController {
  constructor(private readonly content: ContentService) {}

  @Post()
  create(@Req() req: AuthenticatedRequest, @Body() body: CreateContentDto) {
    return this.content.create(req.user.sub, body);
  }

  @Get('me')
  @Header('Cache-Control', 'private, no-store')
  listMine(@Req() req: AuthenticatedRequest) {
    return this.content.listMine(req.user.sub);
  }

  @Get('feed')
  @Header('Cache-Control', 'private, no-store')
  feed(
    @Req() req: AuthenticatedRequest,
    @Query('type') type?: ContentType,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
    @Query('mode') mode?: string,
  ) {
    return this.content.feed(req.user.sub, type, cursor, limit, mode);
  }


  @Get('users/:userId')
  @Header('Cache-Control', 'private, no-store')
  listUserContent(
    @Req() req: AuthenticatedRequest,
    @Param('userId', ParseUUIDPipe) userId: string,
  ) {
    return this.content.listUserContent(req.user.sub, userId);
  }

  @Post(':contentId/view')
  @Header('Cache-Control', 'private, no-store')
  recordView(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
    @Body() body: RecordContentViewDto,
  ) {
    return this.content.recordView(
      req.user.sub,
      contentId,
      body.watchedSeconds,
      body.completed ?? false,
    );
  }

  @Get(':contentId/playback')
  @Header('Cache-Control', 'private, no-store')
  createPlaybackAuthorization(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.content.createPlaybackAuthorization(req.user.sub, contentId);
  }

  @Get(':contentId/download')
  @Header('Cache-Control', 'private, no-store')
  createDownload(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.content.createAuthorizedDownload(req.user.sub, contentId);
  }

  @Get(':contentId/media')
  @Header('Cache-Control', 'private, no-store')
  async getMedia(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    const item = await this.content.getById(req.user.sub, contentId);
    return item.media ?? null;
  }

  @Get(':contentId')
  @Header('Cache-Control', 'private, no-store')
  getById(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.content.getById(req.user.sub, contentId);
  }

  @Patch(':contentId')
  update(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
    @Body() body: UpdateContentDto,
  ) {
    return this.content.update(req.user.sub, contentId, body);
  }

  @Post(':contentId/publish')
  publish(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.content.publish(req.user.sub, contentId);
  }

  @Delete(':contentId')
  archive(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.content.archive(req.user.sub, contentId);
  }
}
