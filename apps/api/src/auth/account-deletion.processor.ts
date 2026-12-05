import { forwardRef, Inject, Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Job, Queue } from 'bullmq';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationsService } from '../notifications/notifications.service';

type AccountDeletionJob = { userId: string };

@Injectable()
@Processor('account-deletion')
export class AccountDeletionProcessor extends WorkerHost implements OnModuleInit {
  private readonly logger = new Logger(AccountDeletionProcessor.name);

  constructor(
    private readonly prisma: PrismaService,
    @Inject(forwardRef(() => NotificationsService)) private readonly notifications: NotificationsService,
    @InjectQueue('account-deletion') private readonly queue: Queue,
  ) {
    super();
  }

  async onModuleInit(): Promise<void> {
    let cursor: string | undefined;
    let reconciled = 0;
    while (true) {
      const pending = await this.prisma.accountDeletionRequest.findMany({
        where: { status: 'PENDING' },
        select: { userId: true, scheduledFor: true },
        orderBy: { userId: 'asc' },
        take: 500,
        ...(cursor ? { skip: 1, cursor: { userId: cursor } } : {}),
      });
      if (pending.length === 0) break;
      for (const request of pending) {
        await this.scheduleDeletionJobs(request.userId, request.scheduledFor);
        reconciled += 1;
      }
      cursor = pending[pending.length - 1].userId;
      if (pending.length < 500) break;
    }
    this.logger.log(`Reconciled ${reconciled} pending account deletion requests`);
  }

  private async scheduleDeletionJobs(userId: string, scheduledFor: Date) {
    const jobs = [
      { name: 'account-deletion-reminder-7d', at: new Date(scheduledFor.getTime() - 7 * 24 * 60 * 60 * 1000) },
      { name: 'account-deletion-reminder-1d', at: new Date(scheduledFor.getTime() - 24 * 60 * 60 * 1000) },
      { name: 'finalize-account-deletion', at: scheduledFor },
    ];
    for (const item of jobs) {
      const jobId = `${item.name}-${userId}`;
      const existing = await this.queue.getJob(jobId);
      if (existing) {
        const state = await existing.getState();
        if (state !== 'failed') continue;
        await existing.remove();
      }
      await this.queue.add(
        item.name,
        { userId },
        {
          jobId,
          delay: Math.max(0, item.at.getTime() - Date.now()),
          attempts: 5,
          backoff: { type: 'exponential', delay: 60_000 },
          removeOnComplete: 1000,
          removeOnFail: false,
        },
      );
    }
  }

  async process(job: Job<AccountDeletionJob>): Promise<void> {
    const { userId } = job.data;
    if (job.name === 'account-deletion-reminder-7d' || job.name === 'account-deletion-reminder-1d') {
      const request = await this.prisma.accountDeletionRequest.findFirst({
        where: { userId, status: 'PENDING', scheduledFor: { gt: new Date() } },
        select: { scheduledFor: true },
      });
      if (!request) return;
      const days = job.name.endsWith('7d') ? 7 : 1;
      const notification = await this.notifications.create({
        recipientId: userId,
        type: 'SYSTEM',
        title: 'Account deletion reminder',
        body: `Your WINNA account is scheduled to be deactivated in ${days} day${days === 1 ? '' : 's'}. You can cancel the request in Settings before ${request.scheduledFor.toISOString()}.`,
        resourceType: 'ACCOUNT_DELETION',
      });
      if (!notification) throw new Error('Account deletion reminder notification could not be persisted');
      return;
    }
    if (job.name !== 'finalize-account-deletion') return;
    const now = new Date();

    await this.prisma.$transaction(async (tx) => {
      const completed = await tx.accountDeletionRequest.updateMany({
        where: { userId, status: 'PENDING', scheduledFor: { lte: now } },
        data: { status: 'COMPLETED', completedAt: now },
      });
      if (completed.count !== 1) return;

      const user = await tx.user.updateMany({
        where: { id: userId, deletedAt: null },
        data: { deletedAt: now },
      });
      await tx.session.updateMany({
        where: { userId, revokedAt: null },
        data: { revokedAt: now },
      });
      if (user.count === 1) {
        await tx.securityAuditEvent.create({
          data: {
            actorId: userId,
            eventType: 'account.deletion.completed',
            outcome: 'SUCCESS',
            subjectId: userId,
            metadata: { mode: 'soft_delete' },
          },
        });
      }
    });

    this.logger.log(`Processed account deletion deadline for user ${userId}`);
  }
}
