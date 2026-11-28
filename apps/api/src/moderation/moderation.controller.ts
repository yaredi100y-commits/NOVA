import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { CreateReportDto } from './dto/create-report.dto';
import { ModerationDecisionDto } from './dto/moderation-decision.dto';
import { ModerationService } from './moderation.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller('moderation')
@UseGuards(JwtAuthGuard)
export class ModerationController {
  constructor(private readonly moderation: ModerationService) {}

  @Post('reports')
  createReport(@Req() req: AuthenticatedRequest, @Body() body: CreateReportDto) {
    return this.moderation.createReport(req.user.sub, body);
  }

  @Get('reports/me')
  listMyReports(@Req() req: AuthenticatedRequest) {
    return this.moderation.listMyReports(req.user.sub);
  }

  @Get('reports/queue')
  @UseGuards(RolesGuard)
  @Roles('MODERATOR', 'ADMINISTRATOR')
  queue() {
    return this.moderation.listQueue();
  }

  @Patch('reports/:reportId/assign')
  @UseGuards(RolesGuard)
  @Roles('MODERATOR', 'ADMINISTRATOR')
  assign(
    @Req() req: AuthenticatedRequest,
    @Param('reportId', ParseUUIDPipe) reportId: string,
  ) {
    return this.moderation.assignToSelf(req.user.sub, reportId);
  }

  @Patch('reports/:reportId/decision')
  @UseGuards(RolesGuard)
  @Roles('MODERATOR', 'ADMINISTRATOR')
  decide(
    @Req() req: AuthenticatedRequest,
    @Param('reportId', ParseUUIDPipe) reportId: string,
    @Body() body: ModerationDecisionDto,
  ) {
    return this.moderation.decide(req.user.sub, reportId, 'RESOLVED', body.notes);
  }

  @Post('reports/:reportId/dismiss')
  @UseGuards(RolesGuard)
  @Roles('MODERATOR', 'ADMINISTRATOR')
  dismiss(
    @Req() req: AuthenticatedRequest,
    @Param('reportId', ParseUUIDPipe) reportId: string,
    @Body() body: ModerationDecisionDto,
  ) {
    return this.moderation.decide(req.user.sub, reportId, 'DISMISSED', body.notes);
  }
}
