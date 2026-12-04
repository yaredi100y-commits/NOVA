import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

export type SecurityAuditInput = {
  actorId?: string | null;
  eventType:
    | 'auth.login.failure'
    | 'security.rate_limit.blocked'
    | 'security.authorization.denied'
    | 'account.session.revoked'
    | 'account.password.reset'
    | 'account.password.changed'
    | 'account.sessions.revoked'
    | 'account.deletion.requested'
    | 'account.deletion.canceled'
    | 'account.deletion.completed';
  outcome: 'SUCCESS' | 'DENIED' | 'FAILURE';
  reason?: string;
  subjectId?: string;
  metadata?: Record<string, string | number | boolean>;
};

@Injectable()
export class SecurityAuditService {
  constructor(private readonly prisma: PrismaService) {}

  async record(input: SecurityAuditInput): Promise<void> {
    // Only explicit, low-sensitivity metadata is accepted. Never pass credentials,
    // tokens, OTPs, raw request bodies, email addresses, or IP addresses here.
    await this.prisma.securityAuditEvent.create({
      data: {
        actorId: input.actorId ?? null,
        eventType: input.eventType,
        outcome: input.outcome,
        reason: input.reason?.slice(0, 80),
        subjectId: input.subjectId?.slice(0, 128),
        metadata: input.metadata ?? {},
      },
    });
  }
}
