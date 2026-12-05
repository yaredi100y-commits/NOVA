import {
  Body, Controller, Delete, Get, Param, ParseUUIDPipe, Patch, Post, Req, UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AddPlaylistItemDto } from './dto/add-playlist-item.dto';
import { CreatePlaylistDto } from './dto/create-playlist.dto';
import { UpdatePlaylistDto } from './dto/update-playlist.dto';
import { ReorderPlaylistItemsDto } from './dto/reorder-playlist-items.dto';
import { PlaylistsService } from './playlists.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('playlists')
@UseGuards(JwtAuthGuard)
export class PlaylistsController {
  constructor(private readonly playlists: PlaylistsService) {}

  @Get()
  list(@Req() req: AuthenticatedRequest) {
    return this.playlists.list(req.user.sub);
  }

  @Post()
  create(@Req() req: AuthenticatedRequest, @Body() body: CreatePlaylistDto) {
    return this.playlists.create(req.user.sub, body);
  }

  @Get(':playlistId')
  get(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
  ) {
    return this.playlists.get(req.user.sub, playlistId);
  }

  @Patch(':playlistId')
  update(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
    @Body() body: UpdatePlaylistDto,
  ) {
    return this.playlists.update(req.user.sub, playlistId, body);
  }

  @Delete(':playlistId')
  remove(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
  ) {
    return this.playlists.remove(req.user.sub, playlistId);
  }

  @Post(':playlistId/items')
  addItem(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
    @Body() body: AddPlaylistItemDto,
  ) {
    return this.playlists.addItem(req.user.sub, playlistId, body.contentId);
  }

  @Patch(':playlistId/items/reorder')
  reorderItems(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
    @Body() body: ReorderPlaylistItemsDto,
  ) {
    return this.playlists.reorderItems(req.user.sub, playlistId, body.contentIds);
  }

  @Delete(':playlistId/items/:contentId')
  removeItem(
    @Req() req: AuthenticatedRequest,
    @Param('playlistId', ParseUUIDPipe) playlistId: string,
    @Param('contentId', ParseUUIDPipe) contentId: string,
  ) {
    return this.playlists.removeItem(req.user.sub, playlistId, contentId);
  }
}
