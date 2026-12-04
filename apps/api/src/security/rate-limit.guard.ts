import { createHash } from 'node:crypto';
import {
  CanActivate,
  ExecutionContext,
  Injectable,
  HttpException,
  HttpStatus,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  RATE_LIMIT_METADATA,
  RateLimitPolicy,
  SKIP_RATE_LIMIT_METADATA,
} from './rate-limit.constants';
import { RateLimitService } from './rate-limit.service';
import { HttpMetricsService } from '../health/http-metrics.service';
import { SecurityAuditService } from './security-audit.service';

@Injectable()
export class RateLimitGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly rateLimits: RateLimitService,
    private readonly securityMetrics: HttpMetricsService,
    private readonly securityAudit: SecurityAuditService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const skip = this.reflector.getAllAndOverride<boolean>(
      SKIP_RATE_LIMIT_METADATA,
      [context.getHandler(), context.getClass()],
    );
    if (skip) return true;

    const policy = this.reflector.getAllAndOverride<RateLimitPolicy>(
      RATE_LIMIT_METADATA,
      [context.getHandler(), context.getClass()],
    ) ?? { limit: 2000, windowSeconds: 60 };

    const request = context.switchToHttp().getRequest<{
      ip?: string;
      socket?: { remoteAddress?: string };
      method?: string;
      route?: { path?: string };
      path?: string;
      body?: { email?: unknown };
    }>();
    // Do not trust X-Forwarded-For unless the deployment explicitly configures
    // a trusted proxy chain in the HTTP adapter.
    const ip = request.ip || request.socket?.remoteAddress || 'unknown';
    const route = request.route?.path ?? request.path ?? 'unknown';
    const scope = `${policy.windowSeconds}:${policy.limit}:${request.method ?? 'GET'}:${route}`;
    const ipResult = await this.rateLimits.consume(
      `winna:rate-limit:ip:${scope}:${ip}`,
      policy.limit,
      policy.windowSeconds,
    );
    if (!ipResult.allowed) {
      this.securityMetrics.recordSecurityEvent('rate_limit_block', 'ip_bucket');
      await this.securityAudit.record({ eventType: 'security.rate_limit.blocked', outcome: 'DENIED', reason: 'ip_bucket' });
      this.throwRateLimited(ipResult.retryAfterSeconds);
    }

    // Add a second privacy-preserving bucket for email-based auth flows. The
    // raw email is never written to Redis keys or logs.
    if (typeof request.body?.email === 'string') {
      const email = request.body.email.trim().toLowerCase();
      if (email.length > 0) {
        const emailHash = createHash('sha256').update(email).digest('hex');
        const accountResult = await this.rateLimits.consume(
          `winna:rate-limit:account:${scope}:${emailHash}`,
          policy.limit,
          policy.windowSeconds,
        );
        if (!accountResult.allowed) {
          this.securityMetrics.recordSecurityEvent('rate_limit_block', 'account_bucket');
          await this.securityAudit.record({ eventType: 'security.rate_limit.blocked', outcome: 'DENIED', reason: 'account_bucket' });
          this.throwRateLimited(accountResult.retryAfterSeconds);
        }
      }
    }
    return true;
  }

  private throwRateLimited(retryAfterSeconds: number): never {
    throw new HttpException({
      statusCode: 429,
      message: 'Too many requests. Please try again later.',
      retryAfterSeconds,
    }, HttpStatus.TOO_MANY_REQUESTS);
  }
}
