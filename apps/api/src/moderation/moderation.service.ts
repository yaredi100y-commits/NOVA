import {
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import {
  ModerationActionType,
  ModerationReportStatus,
  ModerationTargetType,
} from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateReportDto } from './dto/create-report.dto';

@Injectable()
export class ModerationService {
  constructor(private readonly prisma: PrismaService) {}

  async createReport(reporterId: string, input: CreateReportDto) {
    let targetUserId: string | null = null;
    if (input.targetType === ModerationTargetType.USER) {
      targetUserId = input.targetUserId ?? input.targetId;
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(targetUserId)) {
        throw new ConflictException('A valid target account UUID is required');
      }
      if (targetUserId !== input.targetId) {
        throw new ConflictException('For USER reports, targetId must match targetUserId');
      }
      if (targetUserId === reporterId) {
        throw new ConflictException('You cannot report your own account');
      }
      const target = await this.prisma.user.findFirst({
        where: { id: targetUserId, status: 'ACTIVE', deletedAt: null },
        select: { id: true },
      });
      if (!target) throw new NotFoundException('Reported account not found');
    } else if (input.targetType === ModerationTargetType.COMMENT) {
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(input.targetId)) {
        throw new ConflictException('A valid comment UUID is required');
      }
      if (input.targetUserId) {
        throw new ConflictException('targetUserId is derived from the reported comment');
      }
      const comment = await this.prisma.comment.findFirst({
        where: { id: input.targetId, status: 'ACTIVE' },
        select: { id: true, authorId: true },
      });
      if (!comment) throw new NotFoundException('Reported comment not found');
      if (comment.authorId === reporterId) {
        throw new ConflictException('You cannot report your own comment');
      }
      targetUserId = comment.authorId;
    } else if (input.targetUserId) {
      throw new ConflictException('targetUserId is only valid for USER reports');
    }

    return this.prisma.moderationReport.create({
      data: {
        reporterId,
        targetType: input.targetType,
        targetId: input.targetId,
        targetUserId,
        reason: input.reason,
        description: input.description?.trim() || null,
      },
      select: {
        id: true,
        targetType: true,
        targetId: true,
        reason: true,
        description: true,
        status: true,
        createdAt: true,
      },
    });
  }

  listMyReports(reporterId: string) {
    return this.prisma.moderationReport.findMany({
      where: { reporterId },
      orderBy: { createdAt: 'desc' },
      take: 50,
      select: {
        id: true,
        targetType: true,
        targetId: true,
        reason: true,
        description: true,
        status: true,
        createdAt: true,
        updatedAt: true,
        resolvedAt: true,
      },
    });
  }

  listQueue() {
    return this.prisma.moderationReport.findMany({
      where: { status: { in: [ModerationReportStatus.OPEN, ModerationReportStatus.IN_REVIEW] } },
      orderBy: [{ status: 'asc' }, { createdAt: 'asc' }],
      take: 50,
      select: {
        id: true,
        targetType: true,
        targetId: true,
        targetUserId: true,
        reason: true,
        description: true,
        status: true,
        assignedModeratorId: true,
        createdAt: true,
        reporter: { select: { id: true, profile: { select: { displayName: true, username: true } } } },
        actions: {
          orderBy: { createdAt: 'desc' },
          take: 10,
          select: { id: true, action: true, notes: true, fromStatus: true, toStatus: true, createdAt: true, actorId: true },
        },
      },
    });
  }

  async assignToSelf(moderatorId: string, reportId: string) {
    return this.prisma.$transaction(async (tx) => {
      const report = await tx.moderationReport.findUnique({ where: { id: reportId } });
      if (!report) throw new NotFoundException('Report not found');
      if (report.status === ModerationReportStatus.RESOLVED || report.status === ModerationReportStatus.DISMISSED) {
        throw new ConflictException('This report is already closed');
      }
      if (report.assignedModeratorId && report.assignedModeratorId !== moderatorId) {
        throw new ConflictException('This report is assigned to another moderator');
      }
      if (report.assignedModeratorId === moderatorId && report.status === ModerationReportStatus.IN_REVIEW) {
        return { id: report.id, status: report.status, assignedModeratorId: moderatorId };
      }

      const fromStatus = report.status;
      const changed = await tx.moderationReport.updateMany({
        where: {
          id: reportId,
          status: { in: [ModerationReportStatus.OPEN, ModerationReportStatus.IN_REVIEW] },
          OR: [{ assignedModeratorId: null }, { assignedModeratorId: moderatorId }],
        },
        data: { assignedModeratorId: moderatorId, status: ModerationReportStatus.IN_REVIEW },
      });
      if (changed.count !== 1) {
        throw new ConflictException('This report was assigned to another moderator');
      }
      const updated = await tx.moderationReport.findUniqueOrThrow({
        where: { id: reportId },
        select: { id: true, status: true, assignedModeratorId: true },
      });
      const action = report.assignedModeratorId ? ModerationActionType.REVIEW_STARTED : ModerationActionType.ASSIGNED;
      await tx.moderationAction.create({
        data: {
          reportId,
          actorId: moderatorId,
          action,
          fromStatus,
          toStatus: ModerationReportStatus.IN_REVIEW,
        },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: moderatorId,
          eventType: action === ModerationActionType.ASSIGNED
            ? 'moderation.report.assigned'
            : 'moderation.report.review_started',
          outcome: 'SUCCESS',
          subjectId: reportId,
          metadata: { targetType: report.targetType, fromStatus, toStatus: ModerationReportStatus.IN_REVIEW },
        },
      });
      return updated;
    });
  }

  async decide(
    moderatorId: string,
    reportId: string,
    decision: 'RESOLVED' | 'DISMISSED',
    notes?: string,
  ) {
    return this.prisma.$transaction(async (tx) => {
      const report = await tx.moderationReport.findUnique({ where: { id: reportId } });
      if (!report) throw new NotFoundException('Report not found');
      if (report.status !== ModerationReportStatus.OPEN && report.status !== ModerationReportStatus.IN_REVIEW) {
        throw new ConflictException('This report has already been decided');
      }
      if (report.assignedModeratorId && report.assignedModeratorId !== moderatorId) {
        throw new ForbiddenException('This report is assigned to another moderator');
      }

      const toStatus = decision === 'RESOLVED'
        ? ModerationReportStatus.RESOLVED
        : ModerationReportStatus.DISMISSED;
      const changed = await tx.moderationReport.updateMany({
        where: {
          id: reportId,
          status: { in: [ModerationReportStatus.OPEN, ModerationReportStatus.IN_REVIEW] },
          OR: [{ assignedModeratorId: null }, { assignedModeratorId: moderatorId }],
        },
        data: { status: toStatus, resolvedAt: new Date() },
      });
      if (changed.count !== 1) throw new ConflictException('This report has already been decided');

      await tx.moderationAction.create({
        data: {
          reportId,
          actorId: moderatorId,
          action: decision === 'RESOLVED' ? ModerationActionType.RESOLVED : ModerationActionType.DISMISSED,
          notes: notes?.trim() || null,
          fromStatus: report.status,
          toStatus,
        },
      });
      await tx.securityAuditEvent.create({
        data: {
          actorId: moderatorId,
          eventType: decision === 'RESOLVED'
            ? 'moderation.report.resolved'
            : 'moderation.report.dismissed',
          outcome: 'SUCCESS',
          subjectId: reportId,
          metadata: { targetType: report.targetType, fromStatus: report.status, toStatus },
        },
      });
      return { id: reportId, status: toStatus, resolvedAt: new Date() };
    });
  }
}
