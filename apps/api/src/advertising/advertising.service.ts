import { ForbiddenException, Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateCampaignDto } from './dto/create-campaign.dto';
import { CreateCreativeDto } from './dto/create-creative.dto';

@Injectable()
export class AdvertisingService {
  constructor(private readonly prisma: PrismaService) {}

  private async assertPromoteAccess(userId: string): Promise<void> {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: { profile: { select: { accountType: true } } },
    });
    if (!user || !['PERSONAL', 'ARTIST', 'CREATOR', 'BUSINESS'].includes(user.profile?.accountType ?? '')) {
      throw new ForbiddenException('An active WINNA account is required to promote content');
    }
  }

  async createCampaign(userId: string, dto: CreateCampaignDto) {
    await this.assertPromoteAccess(userId);
    if (dto.dailyBudgetMinor !== undefined && dto.dailyBudgetMinor > dto.totalBudgetMinor) {
      throw new BadRequestException('Daily budget cannot exceed total budget');
    }
    const startsAt = dto.startsAt ? new Date(dto.startsAt) : null;
    const endsAt = dto.endsAt ? new Date(dto.endsAt) : null;
    if (startsAt && endsAt && endsAt <= startsAt) {
      throw new BadRequestException('Campaign end must be later than start');
    }
    const targeting = {
      countryCodes: [...new Set(dto.countryCodes ?? [])],
      languages: [...new Set(dto.languages ?? [])],
      targetingPolicy: 'NON_SENSITIVE_CONTEXTUAL_ONLY',
    };
    return this.prisma.$transaction(async (tx) => {
      const campaign = await tx.adCampaign.create({
        data: {
          advertiserId: userId,
          name: dto.name.trim(),
          totalBudgetMinor: BigInt(dto.totalBudgetMinor),
          dailyBudgetMinor: dto.dailyBudgetMinor === undefined ? null : BigInt(dto.dailyBudgetMinor),
          startsAt,
          endsAt,
          targeting,
        },
        select: {
          id: true, name: true, status: true, currency: true,
          totalBudgetMinor: true, dailyBudgetMinor: true, startsAt: true, endsAt: true,
          targeting: true, createdAt: true,
        },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId, eventType: 'advertising.campaign.created', outcome: 'SUCCESS',
          reason: 'advertiser_campaign_management', subjectId: campaign.id,
          metadata: { campaignId: campaign.id },
        },
      });
      return {
        ...campaign,
        totalBudgetMinor: campaign.totalBudgetMinor.toString(),
        dailyBudgetMinor: campaign.dailyBudgetMinor?.toString() ?? null,
      };
    });
  }

  async listCampaigns(userId: string) {
    await this.assertPromoteAccess(userId);
    const campaigns = await this.prisma.adCampaign.findMany({
      where: { advertiserId: userId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      select: {
        id: true, name: true, status: true, currency: true,
        totalBudgetMinor: true, dailyBudgetMinor: true, startsAt: true, endsAt: true,
        targeting: true, createdAt: true,
        _count: { select: { creatives: true } },
      },
    });
    return campaigns.map((campaign) => ({
      ...campaign,
      totalBudgetMinor: campaign.totalBudgetMinor.toString(),
      dailyBudgetMinor: campaign.dailyBudgetMinor?.toString() ?? null,
    }));
  }

  async createCreative(userId: string, campaignId: string, dto: CreateCreativeDto) {
    await this.assertPromoteAccess(userId);
    const campaign = await this.prisma.adCampaign.findFirst({
      where: { id: campaignId, advertiserId: userId, status: 'DRAFT' },
      select: { id: true },
    });
    if (!campaign) throw new NotFoundException('Draft campaign not found');

    let mediaObjectKey: string | null = null;
    if (dto.mediaAssetId) {
      const asset = await this.prisma.mediaAsset.findFirst({
        where: {
          id: dto.mediaAssetId,
          ownerId: userId,
          purpose: 'AD_CREATIVE',
          status: 'READY',
          processedObjectKey: { not: null },
        },
        select: { processedObjectKey: true, processedMimeType: true },
      });
      if (!asset?.processedObjectKey ||
          !(asset.processedMimeType?.startsWith('image/') || asset.processedMimeType?.startsWith('video/'))) {
        throw new BadRequestException('Ad media must belong to you and finish image/video security processing first');
      }
      mediaObjectKey = asset.processedObjectKey;
    }

    return this.prisma.$transaction(async (tx) => {
      const creative = await tx.adCreative.create({
        data: {
          campaignId,
          name: dto.name.trim(),
          placement: dto.placement,
          headline: dto.headline.trim(),
          body: dto.body?.trim(),
          destinationUrl: dto.destinationUrl,
          mediaObjectKey,
        },
        select: {
          id: true, campaignId: true, name: true, status: true, placement: true,
          headline: true, body: true, destinationUrl: true, mediaObjectKey: true, createdAt: true,
        },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId, eventType: 'advertising.creative.created', outcome: 'SUCCESS',
          reason: 'advertiser_campaign_management', subjectId: creative.id,
          metadata: { campaignId, creativeId: creative.id, placement: creative.placement },
        },
      });
      return creative;
    });
  }

  async submitCampaign(userId: string, campaignId: string) {
    await this.assertPromoteAccess(userId);
    return this.prisma.$transaction(async (tx) => {
      const campaign = await tx.adCampaign.findFirst({
        where: { id: campaignId, advertiserId: userId, status: 'DRAFT' },
        select: { id: true, _count: { select: { creatives: true } } },
      });
      if (!campaign) throw new NotFoundException('Draft campaign not found');
      if (campaign._count.creatives < 1) {
        throw new BadRequestException('Add at least one creative before submitting the campaign');
      }
      const changed = await tx.adCampaign.updateMany({
        where: { id: campaignId, advertiserId: userId, status: 'DRAFT' },
        data: { status: 'PENDING_REVIEW' },
      });
      if (changed.count !== 1) throw new BadRequestException('Campaign state changed; refresh and retry');
      await tx.adCreative.updateMany({
        where: { campaignId, status: 'DRAFT' },
        data: { status: 'PENDING_REVIEW' },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: userId, eventType: 'advertising.campaign.submitted', outcome: 'SUCCESS',
          reason: 'advertiser_campaign_management', subjectId: campaignId,
          metadata: { campaignId, status: 'PENDING_REVIEW' },
        },
      });
      return { campaignId, status: 'PENDING_REVIEW' as const };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }
  async reviewCampaign(actorId: string, campaignId: string, decision: 'APPROVE' | 'REJECT', notes?: string) {
    return this.prisma.$transaction(async (tx) => {
      const campaign = await tx.adCampaign.findFirst({
        where: { id: campaignId, status: 'PENDING_REVIEW' },
        select: { id: true },
      });
      if (!campaign) throw new NotFoundException('Campaign awaiting review not found');
      const status = decision === 'APPROVE' ? 'APPROVED' : 'REJECTED';
      const changed = await tx.adCampaign.updateMany({
        where: { id: campaignId, status: 'PENDING_REVIEW' },
        data: { status },
      });
      if (changed.count !== 1) throw new BadRequestException('Campaign review state changed; refresh and retry');
      await tx.adCreative.updateMany({
        where: { campaignId, status: 'PENDING_REVIEW' },
        data: { status: decision === 'APPROVE' ? 'APPROVED' : 'REJECTED' },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId, eventType: 'advertising.campaign.reviewed', outcome: 'SUCCESS',
          reason: 'platform_owner_advertising_review', subjectId: campaignId,
          metadata: { campaignId, decision, notes: notes?.trim() || null, status },
        },
      });
      return { campaignId, status };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  async getCampaignReport(userId: string, campaignId: string) {
    await this.assertPromoteAccess(userId);
    const campaign = await this.prisma.adCampaign.findFirst({
      where: { id: campaignId, advertiserId: userId },
      select: { id: true, name: true, currency: true, totalBudgetMinor: true },
    });
    if (!campaign) throw new NotFoundException('Campaign not found');
    const grouped = await this.prisma.adDeliveryEvent.groupBy({
      by: ['eventType'],
      where: { campaignId },
      _count: { _all: true },
      _sum: { chargeMinor: true },
    });
    const events = grouped.map((entry) => ({
      eventType: entry.eventType,
      count: entry._count._all,
      chargedMinor: (entry._sum.chargeMinor ?? BigInt(0)).toString(),
    }));
    const charged = grouped.reduce((total, entry) => total + (entry._sum.chargeMinor ?? BigInt(0)), BigInt(0));
    return {
      campaign: { ...campaign, totalBudgetMinor: campaign.totalBudgetMinor.toString() },
      events,
      recordedChargesMinor: charged.toString(),
      currency: campaign.currency,
    };
  }

  async listBudgetTransactions(userId: string, campaignId: string) {
    await this.assertPromoteAccess(userId);
    const campaign = await this.prisma.adCampaign.findFirst({
      where: { id: campaignId, advertiserId: userId },
      select: { id: true },
    });
    if (!campaign) throw new NotFoundException('Campaign not found');
    const entries = await this.prisma.adBudgetTransaction.findMany({
      where: { campaignId, advertiserId: userId },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 100,
      select: { id: true, type: true, amountMinor: true, currency: true, reference: true, description: true, createdAt: true },
    });
    return entries.map((entry) => ({ ...entry, amountMinor: entry.amountMinor.toString() }));
  }

}
