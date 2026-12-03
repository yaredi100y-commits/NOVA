import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { ManageableRoleCode } from './dto/change-user-role.dto';
import { ListUsersDto } from './dto/list-users.dto';

@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  listRoles() {
    return this.prisma.role.findMany({
      where: { code: { in: ['MEMBER', 'MODERATOR', 'ADMINISTRATOR', 'PLATFORM_OWNER'] } },
      orderBy: { code: 'asc' },
      select: { code: true, name: true, description: true },
    });
  }

  async listUsers(query: ListUsersDto) {
    const page = query.page ?? 1;
    const pageSize = query.pageSize ?? 20;
    const search = query.search?.trim();
    const where: Prisma.UserWhereInput = {
      deletedAt: null,
      ...(query.status ? { status: query.status } : {}),
      ...(search ? {
        OR: [
          { emailNormalized: { contains: search.toLowerCase() } },
          { profile: { is: { usernameNormalized: { contains: search.toLowerCase() } } } },
          { profile: { is: { displayName: { contains: search, mode: 'insensitive' } } } },
        ],
      } : {}),
    };
    const [total, items] = await this.prisma.$transaction([
      this.prisma.user.count({ where }),
      this.prisma.user.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: {
          id: true,
          email: true,
          status: true,
          createdAt: true,
          profile: { select: { displayName: true, username: true, accountType: true, avatarObjectKey: true } },
          roles: { select: { role: { select: { code: true } } } },
        },
      }),
    ]);
    return {
      items: items.map((user) => ({
        ...user,
        roles: user.roles.map((entry) => entry.role.code),
      })),
      pagination: { page, pageSize, total, totalPages: Math.ceil(total / pageSize) },
    };
  }

  async changeAccountStatus(actorId: string, userId: string, status: 'ACTIVE' | 'SUSPENDED') {
    if (actorId === userId) throw new ConflictException('Administrators cannot change their own account status');
    return this.prisma.$transaction(async (tx) => {
      const target = await tx.user.findFirst({
        where: { id: userId, deletedAt: null },
        select: { id: true, status: true, roles: { select: { role: { select: { code: true } } } } },
      });
      if (!target) throw new NotFoundException('Account not found');
      if (target.roles.some((entry) => entry.role.code === 'PLATFORM_OWNER')) {
        throw new ConflictException('Platform Owner accounts cannot be suspended through this endpoint');
      }
      if (target.status === status) throw new ConflictException(`Account is already ${status.toLowerCase()}`);
      if (status === 'ACTIVE' && target.status !== 'SUSPENDED') {
        throw new ConflictException('Only suspended accounts can be restored');
      }
      if (status === 'SUSPENDED' && target.status !== 'ACTIVE') {
        throw new ConflictException('Only active accounts can be suspended');
      }

      const changed = await tx.user.updateMany({
        where: { id: userId, status: target.status, deletedAt: null },
        data: { status },
      });
      if (changed.count !== 1) throw new ConflictException('Account status changed concurrently; refresh and retry');

      if (status === 'SUSPENDED') {
        await tx.session.updateMany({
          where: { userId, revokedAt: null },
          data: { revokedAt: new Date() },
        });
      }
      await tx.securityAuditEvent.create({
        data: {
          actorId,
          eventType: status === 'SUSPENDED' ? 'admin.user.suspended' : 'admin.user.restored',
          outcome: 'SUCCESS',
          reason: 'platform_owner_account_management',
          subjectId: userId,
          metadata: { fromStatus: target.status, toStatus: status },
        },
      });
      return { userId, status, updated: true };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  async getUserRoles(userId: string) {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: {
        id: true,
        profile: { select: { displayName: true, username: true } },
        roles: { select: { role: { select: { code: true, name: true } }, assignedAt: true } },
      },
    });
    if (!user) throw new NotFoundException('Active account not found');
    return user;
  }

  async getDashboardOverview() {
    const since = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000);
    const [totalUsers, activeUsers, newUsers30d, totalContent, publishedContent, openReports, inReviewReports, unresolvedMedia, auditEvents30d, totalAdCampaigns, pendingAdCampaigns, activeAdCampaigns] = await Promise.all([
      this.prisma.user.count({ where: { deletedAt: null } }),
      this.prisma.user.count({ where: { status: 'ACTIVE', deletedAt: null } }),
      this.prisma.user.count({ where: { createdAt: { gte: since }, deletedAt: null } }),
      this.prisma.contentItem.count(),
      this.prisma.contentItem.count({ where: { status: 'PUBLISHED' } }),
      this.prisma.moderationReport.count({ where: { status: 'OPEN' } }),
      this.prisma.moderationReport.count({ where: { status: 'IN_REVIEW' } }),
      this.prisma.mediaAsset.count({ where: { status: { in: ['PENDING', 'UPLOADED', 'PROCESSING'] } } }),
      this.prisma.securityAuditEvent.count({ where: { createdAt: { gte: since } } }),
      this.prisma.adCampaign.count(),
      this.prisma.adCampaign.count({ where: { status: 'PENDING_REVIEW' } }),
      this.prisma.adCampaign.count({ where: { status: 'ACTIVE' } }),
    ]);
    return {
      generatedAt: new Date().toISOString(),
      window: '30d',
      users: { total: totalUsers, active: activeUsers, newLast30Days: newUsers30d },
      content: { total: totalContent, published: publishedContent },
      moderation: { openReports, inReviewReports },
      media: { awaitingProcessing: unresolvedMedia },
      security: { auditEventsLast30Days: auditEvents30d },
      advertising: { status: 'FOUNDATION_READY', campaigns: { total: totalAdCampaigns, pendingReview: pendingAdCampaigns, active: activeAdCampaigns }, delivery: 'NOT_LIVE', billing: 'NOT_CONNECTED' },
    };
  }

  async getUserStatistics() {
    const [total, byStatus, newLast30Days] = await Promise.all([
      this.prisma.user.count({ where: { deletedAt: null } }),
      this.prisma.user.groupBy({ by: ['status'], where: { deletedAt: null }, _count: { _all: true } }),
      this.prisma.user.count({ where: { deletedAt: null, createdAt: { gte: new Date(Date.now() - 30 * 24 * 60 * 60 * 1000) } } }),
    ]);
    return { total, newLast30Days, byStatus: byStatus.map((entry) => ({ status: entry.status, count: entry._count._all })) };
  }

  async getContentStatistics() {
    const [total, byStatus, byType] = await Promise.all([
      this.prisma.contentItem.count(),
      this.prisma.contentItem.groupBy({ by: ['status'], _count: { _all: true } }),
      this.prisma.contentItem.groupBy({ by: ['type'], _count: { _all: true } }),
    ]);
    return { total, byStatus: byStatus.map((entry) => ({ status: entry.status, count: entry._count._all })), byType: byType.map((entry) => ({ type: entry.type, count: entry._count._all })) };
  }

  async getModerationStatistics() {
    const [total, byStatus, recent] = await Promise.all([
      this.prisma.moderationReport.count(),
      this.prisma.moderationReport.groupBy({ by: ['status'], _count: { _all: true } }),
      this.prisma.moderationReport.count({ where: { createdAt: { gte: new Date(Date.now() - 30 * 24 * 60 * 60 * 1000) } } }),
    ]);
    return { total, createdLast30Days: recent, byStatus: byStatus.map((entry) => ({ status: entry.status, count: entry._count._all })) };
  }

  async assignRole(actorId: string, userId: string, roleCode: ManageableRoleCode) {
    this.assertNotSelf(actorId, userId);
    return this.prisma.$transaction(async (tx) => {
      const target = await tx.user.findFirst({ where: { id: userId, status: 'ACTIVE', deletedAt: null }, select: { id: true } });
      if (!target) throw new NotFoundException('Active account not found');
      const role = await tx.role.findUnique({ where: { code: roleCode }, select: { id: true, code: true } });
      if (!role) throw new NotFoundException('Role definition not found');
      const existing = await tx.userRole.findUnique({ where: { userId_roleId: { userId, roleId: role.id } }, select: { userId: true } });
      if (existing) throw new ConflictException('Account already has this role');
      await tx.userRole.create({ data: { userId, roleId: role.id, assignedBy: actorId } });
      await tx.securityAuditEvent.create({ data: { actorId, eventType: 'admin.role.assigned', outcome: 'SUCCESS', reason: 'platform_owner_role_management', subjectId: userId, metadata: { roleCode: role.code, operation: 'assign' } } });
      return { userId, roleCode: role.code, assigned: true };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  async revokeRole(actorId: string, userId: string, roleCode: ManageableRoleCode) {
    this.assertNotSelf(actorId, userId);
    return this.prisma.$transaction(async (tx) => {
      const target = await tx.user.findFirst({ where: { id: userId, status: 'ACTIVE', deletedAt: null }, select: { id: true } });
      if (!target) throw new NotFoundException('Active account not found');
      const role = await tx.role.findUnique({ where: { code: roleCode }, select: { id: true, code: true } });
      if (!role) throw new NotFoundException('Role definition not found');
      const removed = await tx.userRole.deleteMany({ where: { userId, roleId: role.id } });
      if (removed.count !== 1) throw new NotFoundException('Role assignment not found');
      await tx.securityAuditEvent.create({ data: { actorId, eventType: 'admin.role.revoked', outcome: 'SUCCESS', reason: 'platform_owner_role_management', subjectId: userId, metadata: { roleCode: role.code, operation: 'revoke' } } });
      return { userId, roleCode: role.code, revoked: true };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  private assertNotSelf(actorId: string, userId: string): void {
    if (actorId === userId) throw new ConflictException('Administrators cannot change their own roles');
  }
}
