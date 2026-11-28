import { AdminService } from './admin.service';
import { PrismaService } from '../prisma/prisma.service';

describe('AdminService dashboard statistics', () => {
  const prisma = {
    user: { count: jest.fn(), groupBy: jest.fn() },
    contentItem: { count: jest.fn(), groupBy: jest.fn() },
    moderationReport: { count: jest.fn(), groupBy: jest.fn() },
    mediaAsset: { count: jest.fn() },
    securityAuditEvent: { count: jest.fn() },
    adCampaign: { count: jest.fn() },
  } as unknown as PrismaService;

  let service: AdminService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new AdminService(prisma);
  });

  it('returns aggregate overview counts without exposing account identifiers', async () => {
    const counts = [120, 100, 12, 340, 280, 8, 3, 5, 21, 14, 4, 2];
    (prisma.user.count as jest.Mock).mockResolvedValueOnce(counts[0]).mockResolvedValueOnce(counts[1]).mockResolvedValueOnce(counts[2]);
    (prisma.contentItem.count as jest.Mock).mockResolvedValueOnce(counts[3]).mockResolvedValueOnce(counts[4]);
    (prisma.moderationReport.count as jest.Mock).mockResolvedValueOnce(counts[5]).mockResolvedValueOnce(counts[6]);
    (prisma.mediaAsset.count as jest.Mock).mockResolvedValueOnce(counts[7]);
    (prisma.securityAuditEvent.count as jest.Mock).mockResolvedValueOnce(counts[8]);
    (prisma.adCampaign.count as jest.Mock).mockResolvedValueOnce(counts[9]).mockResolvedValueOnce(counts[10]).mockResolvedValueOnce(counts[11]);

    const result = await service.getDashboardOverview();

    expect(result.users).toEqual({ total: 120, active: 100, newLast30Days: 12 });
    expect(result.content).toEqual({ total: 340, published: 280 });
    expect(result.moderation).toEqual({ openReports: 8, inReviewReports: 3 });
    expect(result.media).toEqual({ awaitingProcessing: 5 });
    expect(result.security).toEqual({ auditEventsLast30Days: 21 });
    expect(result.advertising).toEqual({ status: 'FOUNDATION_READY', campaigns: { total: 14, pendingReview: 4, active: 2 }, delivery: 'NOT_LIVE', billing: 'NOT_CONNECTED' });
    expect(JSON.stringify(result)).not.toContain('email');
    expect(JSON.stringify(result)).not.toContain('userId');
  });

  it('groups user statuses without returning personal data', async () => {
    (prisma.user.count as jest.Mock).mockResolvedValueOnce(7).mockResolvedValueOnce(2);
    (prisma.user.groupBy as jest.Mock).mockResolvedValue([{ status: 'ACTIVE', _count: { _all: 7 } }]);

    await expect(service.getUserStatistics()).resolves.toEqual({
      total: 7,
      newLast30Days: 2,
      byStatus: [{ status: 'ACTIVE', count: 7 }],
    });
  });

  it('groups content status and type', async () => {
    (prisma.contentItem.count as jest.Mock).mockResolvedValue(5);
    (prisma.contentItem.groupBy as jest.Mock)
      .mockResolvedValueOnce([{ status: 'PUBLISHED', _count: { _all: 4 } }])
      .mockResolvedValueOnce([{ type: 'VIDEO', _count: { _all: 5 } }]);

    await expect(service.getContentStatistics()).resolves.toEqual({
      total: 5,
      byStatus: [{ status: 'PUBLISHED', count: 4 }],
      byType: [{ type: 'VIDEO', count: 5 }],
    });
  });
});
