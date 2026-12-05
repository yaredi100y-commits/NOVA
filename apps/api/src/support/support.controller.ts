import {
  Body, Controller, Get, Param, ParseUUIDPipe, Patch, Post, Query, Req, UseGuards,
} from '@nestjs/common';
import { SupportTicketStatus } from '@prisma/client';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { CreateSupportTicketDto } from './dto/create-support-ticket.dto';
import { CreateSupportMessageDto } from './dto/create-support-message.dto';
import { UpdateSupportTicketStatusDto } from './dto/update-support-ticket-status.dto';
import { SupportService } from './support.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('support')
@UseGuards(JwtAuthGuard)
export class SupportController {
  constructor(private readonly support: SupportService) {}

  @Post('tickets')
  create(@Req() req: AuthenticatedRequest, @Body() body: CreateSupportTicketDto) {
    return this.support.create(req.user.sub, body);
  }

  @Get('tickets')
  listMine(@Req() req: AuthenticatedRequest) {
    return this.support.listMine(req.user.sub);
  }

  @Get('tickets/:ticketId')
  getMine(@Req() req: AuthenticatedRequest, @Param('ticketId', ParseUUIDPipe) ticketId: string) {
    return this.support.getMine(req.user.sub, ticketId);
  }

  @Post('tickets/:ticketId/messages')
  addMessage(
    @Req() req: AuthenticatedRequest,
    @Param('ticketId', ParseUUIDPipe) ticketId: string,
    @Body() body: CreateSupportMessageDto,
  ) {
    return this.support.addCustomerMessage(req.user.sub, ticketId, body.message);
  }

  @Get('staff/tickets')
  @UseGuards(RolesGuard)
  @Roles('PLATFORM_OWNER', 'ADMIN', 'SUPER_ADMIN', 'ADMINISTRATOR', 'MODERATOR')
  listForStaff(@Query('status') status?: SupportTicketStatus) {
    return this.support.listForStaff(status);
  }

  @Post('staff/tickets/:ticketId/messages')
  @UseGuards(RolesGuard)
  @Roles('PLATFORM_OWNER', 'ADMIN', 'SUPER_ADMIN', 'ADMINISTRATOR', 'MODERATOR')
  staffReply(
    @Req() req: AuthenticatedRequest,
    @Param('ticketId', ParseUUIDPipe) ticketId: string,
    @Body() body: CreateSupportMessageDto,
  ) {
    return this.support.staffReply(req.user.sub, ticketId, body.message);
  }

  @Patch('staff/tickets/:ticketId/status')
  @UseGuards(RolesGuard)
  @Roles('PLATFORM_OWNER', 'ADMIN', 'SUPER_ADMIN', 'ADMINISTRATOR', 'MODERATOR')
  setStatus(
    @Param('ticketId', ParseUUIDPipe) ticketId: string,
    @Body() body: UpdateSupportTicketStatusDto,
  ) {
    return this.support.setStatus(ticketId, body.status);
  }
}
