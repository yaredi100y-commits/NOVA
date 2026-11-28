import { ForbiddenException, BadRequestException } from '@nestjs/common';
import { AdvertisingService } from './advertising.service';
import { PrismaService } from '../prisma/prisma.service';

describe('AdvertisingService', () => {
  const prisma = {
    user: { findFirst: jest.fn() },
    adCampaign: { create: jest.fn(), findMany: jest.fn(), findFirst: jest.fn(), updateMany: jest.fn() },
    adCreative: { create: jest.fn(), updateMany: jest.fn() },
    securityAuditEvent: { create: jest.fn() },
    $transaction: jest.fn(),
  } as unknown as PrismaService;

  let service: AdvertisingService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new AdvertisingService(prisma);
  });

  it('rejects accounts that are not active advertisers', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'PERSONAL' },
    });

    await expect(service.createCampaign('user-1', {
      name: 'Campaign', totalBudgetMinor: 10000,
    })).rejects.toBeInstanceOf(ForbiddenException);
  });

  it('rejects a daily budget greater than the total budget', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'ADVERTISER' },
    });

    await expect(service.createCampaign('user-1', {
      name: 'Campaign', totalBudgetMinor: 10000, dailyBudgetMinor: 12000,
    })).rejects.toBeInstanceOf(BadRequestException);
  });

  it('rejects an end date that is not later than the start date', async () => {
    (prisma.user.findFirst as jest.Mock).mockResolvedValue({
      profile: { accountType: 'ADVERTISER' },
    });

    await expect(service.createCampaign('user-1', {
      name: 'Campaign',
      totalBudgetMinor: 10000,
      startsAt: '2026-12-01T00:00:00.000Z',
      endsAt: '2026-11-30T00:00:00.000Z',
    })).rejects.toBeInstanceOf(BadRequestException);
  });
});
