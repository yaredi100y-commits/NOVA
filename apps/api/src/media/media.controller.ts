import {
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Post,
  Body,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { CreateMediaUploadDto } from './dto/create-media-upload.dto';
import { MediaStorageService } from './media-storage.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('media')
@UseGuards(JwtAuthGuard)
export class MediaController {
  constructor(private readonly media: MediaStorageService) {}

  @Post('uploads')
  createUpload(@Req() req: AuthenticatedRequest, @Body() body: CreateMediaUploadDto) {
    return this.media.createUpload(req.user.sub, body);
  }

  @Post('uploads/:assetId/complete')
  completeUpload(
    @Req() req: AuthenticatedRequest,
    @Param('assetId', ParseUUIDPipe) assetId: string,
  ) {
    return this.media.completeUpload(req.user.sub, assetId);
  }

  @Get(':assetId')
  status(
    @Req() req: AuthenticatedRequest,
    @Param('assetId', ParseUUIDPipe) assetId: string,
  ) {
    return this.media.getStatus(req.user.sub, assetId);
  }

  @Get(':assetId/download')
  download(
    @Req() req: AuthenticatedRequest,
    @Param('assetId', ParseUUIDPipe) assetId: string,
  ) {
    return this.media.createDownloadUrl(req.user.sub, assetId);
  }
}
