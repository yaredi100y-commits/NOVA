import { Body, Controller, Get, Param, ParseUUIDPipe, Post, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';
import { CreateCampaignDto } from './dto/create-campaign.dto';
import { CreateCreativeDto } from './dto/create-creative.dto';
import { ReviewCampaignDto } from './dto/review-campaign.dto';
import { AdvertisingService } from './advertising.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller({ path: 'advertising', version: '1' })
@UseGuards(JwtAuthGuard)
export class AdvertisingController {
  constructor(private readonly advertising: AdvertisingService) {}

  @Post('campaigns')
  createCampaign(@Req() req: AuthenticatedRequest, @Body() dto: CreateCampaignDto) {
    return this.advertising.createCampaign(req.user.sub, dto);
  }

  @Get('campaigns')
  listCampaigns(@Req() req: AuthenticatedRequest) {
    return this.advertising.listCampaigns(req.user.sub);
  }

  @Post('campaigns/:campaignId/creatives')
  createCreative(
    @Req() req: AuthenticatedRequest,
    @Param('campaignId', ParseUUIDPipe) campaignId: string,
    @Body() dto: CreateCreativeDto,
  ) {
    return this.advertising.createCreative(req.user.sub, campaignId, dto);
  }

  @Post('campaigns/:campaignId/submit')
  submitCampaign(
    @Req() req: AuthenticatedRequest,
    @Param('campaignId', ParseUUIDPipe) campaignId: string,
  ) {
    return this.advertising.submitCampaign(req.user.sub, campaignId);
  }

  @Get('campaigns/:campaignId/report')
  campaignReport(
    @Req() req: AuthenticatedRequest,
    @Param('campaignId', ParseUUIDPipe) campaignId: string,
  ) {
    return this.advertising.getCampaignReport(req.user.sub, campaignId);
  }

  @Get('campaigns/:campaignId/budget-ledger')
  campaignBudgetLedger(
    @Req() req: AuthenticatedRequest,
    @Param('campaignId', ParseUUIDPipe) campaignId: string,
  ) {
    return this.advertising.listBudgetTransactions(req.user.sub, campaignId);
  }

  @Post('admin/campaigns/:campaignId/review')
  @UseGuards(RolesGuard)
  @Roles('PLATFORM_OWNER')
  reviewCampaign(
    @Req() req: AuthenticatedRequest,
    @Param('campaignId', ParseUUIDPipe) campaignId: string,
    @Body() dto: ReviewCampaignDto,
  ) {
    return this.advertising.reviewCampaign(req.user.sub, campaignId, dto.decision, dto.notes);
  }

}
