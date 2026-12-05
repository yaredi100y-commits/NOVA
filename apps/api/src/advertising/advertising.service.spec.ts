import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { AdvertisingService } from './advertising.service';
import { PrismaService } from '../prisma/prisma.service';

describe('AdvertisingService', () => {
  const prisma = {
    user: { findFirst: jest.fn() },
    adCampaign: { create: jest.fn(), findMany: jest.fn(), findFirst: jest.fn(), updateMany: jest.fn() },
    adCreative: { create: jest.fn(), updateMany: jest.fn() },
    mediaAsset: { findFirst: jest.fn() },
    securityAuditEvent: { create: jest.fn() },
    $transaction: jest.fn(),
  } as unknown as PrismaService;

  let service: AdvertisingService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new AdvertisingService(prisma);
  });

  it('rejects users without an active WINNA profile', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue(null);

    await expect(service.createCampaign('user-1', {
      name: 'Campaign', totalBudgetMinor: 10000,
    })).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('rejects a daily budget greater than the total budget', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'PERSONAL' },
    });

    await expect(service.createCampaign('user-1', {
      name: 'Campaign', totalBudgetMinor: 10000, dailyBudgetMinor: 12000,
    })).rejects.toBeInstanceOf(BadRequestException);
  });

  it('rejects an end date that is not later than the start date', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'ARTIST' },
    });

    await expect(service.createCampaign('user-1', {
      name: 'Campaign',
      totalBudgetMinor: 10000,
      startsAt: '2026-12-01T00:00:00.000Z',
      endsAt: '2026-11-30T00:00:00.000Z',
    })).rejects.toBeInstanceOf(BadRequestException);
  });

  it('attaches only an owner-owned READY ad image or video asset', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'CREATOR' },
    });
    (prisma.adCampaign.findFirst as jest.Mock).mockResolvedValue({ id: 'campaign-1' });
    (prisma.mediaAsset.findFirst as jest.Mock).mockResolvedValue({
      processedObjectKey: 'processed/user-1/ad-asset/media.mp4',
      processedMimeType: 'video/mp4',
    });
    (prisma.$transaction as jest.Mock).mockImplementation(async (callback: (tx: any) => unknown) =>
      callback({
        adCreative: { create: jest.fn().mockImplementation(({ data }) => data) },
        securityAuditEvent: { create: jest.fn() },
      }),
    );

    const result = await service.createCreative('user-1', 'campaign-1', {
      name: 'Launch video',
      placement: 'VIDEO' as never,
      headline: 'Discover Winna',
      mediaAssetId: 'asset-1',
    });

    expect(prisma.mediaAsset.findFirst).toHaveBeenCalledWith({
      where: {
        id: 'asset-1',
        ownerId: 'user-1',
        purpose: 'AD_CREATIVE',
        status: 'READY',
        processedObjectKey: { not: null },
      },
      select: { processedObjectKey: true, processedMimeType: true },
    });
    expect(result).toEqual(expect.objectContaining({
      mediaObjectKey: 'processed/user-1/ad-asset/media.mp4',
    }));
  });

  it('rejects ad media that is not owned and READY', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'PERSONAL' },
    });
    (prisma.adCampaign.findFirst as jest.Mock).mockResolvedValue({ id: 'campaign-1' });
    (prisma.mediaAsset.findFirst as jest.Mock).mockResolvedValue(null);

    await expect(service.createCreative('user-1', 'campaign-1', {
      name: 'Launch image',
      placement: 'FEED' as never,
      headline: 'Discover Winna',
      mediaAssetId: 'asset-from-another-user',
    })).rejects.toBeInstanceOf(BadRequestException);
  });

});
