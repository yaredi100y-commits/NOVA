import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Job, Queue } from 'bullmq';
import { PrismaService } from '../prisma/prisma.service';

type AccountDeletionJob = { userId: string };

@Injectable()
@Processor('account-deletion')
export class AccountDeletionProcessor extends WorkerHost implements OnModuleInit {
  private readonly logger = new Logger(AccountDeletionProcessor.name);

  constructor(
    private readonly prisma: PrismaService,
    @InjectQueue('account-deletion') private readonly queue: Queue,
  ) {
    super();
  }

  async onModuleInit(): Promise<void> {
    const pending = await this.prisma.accountDeletionRequest.findMany({
      where: { status: 'PENDING' },
      select: { userId: true, scheduledFor: true },
      take: 5000,
    });
    for (const request of pending) {
      await this.queue.add(
        'finalize-account-deletion',
        { userId: request.userId },
        {
          jobId: `account-deletion-${request.userId}`,
          delay: Math.max(0, request.scheduledFor.getTime() - Date.now()),
          attempts: 5,
          backoff: { type: 'exponential', delay: 60_000 },
          removeOnComplete: 1000,
          removeOnFail: false,
        },
      );
    }
    this.logger.log(`Reconciled ${pending.length} pending account deletion requests`);
  }

  async process(job: Job<AccountDeletionJob>): Promise<void> {
    if (job.name !== 'finalize-account-deletion') return;
    const { userId } = job.data;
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
