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
  listMine(@Req() req: AuthenticatedRequest) {
    return this.content.listMine(req.user.sub);
  }

  @Get('feed')
  feed(
    @Req() req: AuthenticatedRequest,
    @Query('type') type?: ContentType,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
  ) {
    return this.content.feed(req.user.sub, type, cursor, limit);
  }


  @Get(':contentId/media')
  @Header('Cache-Control', 'private, no-store')
  async getMedia(
    @Req() req: AuthenticatedRequest,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    const item = await this.content.getById(req.user.sub, contentId);
    if (!item.mediaObjectKey) {
      return {
        mediaUrl: null,
        thumbnailUrl: null,
        mimeType: null,
        durationSeconds: null,
        expiresAt: null,
      };
    }
    return this.content.getMediaDelivery(item);
  }

  @Get(':contentId')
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
