import { Controller, Get, Header, Query } from '@nestjs/common';
import { ContentType } from '@prisma/client';
import { RateLimit } from '../security/rate-limit.decorator';
import { ContentService } from './content.service';

@Controller('content')
export class PublicContentController {
  constructor(private readonly content: ContentService) {}

  @RateLimit({ limit: 60, windowSeconds: 60 })
  @Get('public/feed')
  @Header('Cache-Control', 'public, max-age=30, stale-while-revalidate=60')
  feed(
    @Query('type') type?: ContentType,
    @Query('cursor') cursor?: string,
    @Query('limit') limit?: string,
    @Query('mode') mode?: string,
  ) {
    return this.content.publicFeed(type, cursor, limit, mode);
  }
}
