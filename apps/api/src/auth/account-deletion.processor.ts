import { Injectable, Logger } from '@nestjs/common';
import { Processor, WorkerHost } from '@nestjs/bullmq';
import { Job } from 'bullmq';
import { PrismaService } from '../prisma/prisma.service';

type AccountDeletionJob = { userId: string };

@Injectable()
@Processor('account-deletion')
export class AccountDeletionProcessor extends WorkerHost {
  private readonly logger = new Logger(AccountDeletionProcessor.name);

  constructor(private readonly prisma: PrismaService) {
    super();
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
