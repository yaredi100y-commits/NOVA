import {
  CanActivate,
  ExecutionContext,
  Injectable,
  TooManyRequestsException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import {
  RATE_LIMIT_METADATA,
  RateLimitPolicy,
  SKIP_RATE_LIMIT_METADATA,
} from './rate-limit.constants';
import { RateLimitService } from './rate-limit.service';

@Injectable()
export class RateLimitGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly rateLimits: RateLimitService,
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
    }>();
    // Do not trust X-Forwarded-For unless the deployment explicitly configures
    // a trusted proxy chain in the HTTP adapter.
    const ip = request.ip || request.socket?.remoteAddress || 'unknown';
    const route = request.route?.path ?? request.path ?? 'unknown';
    const key = `nova:rate-limit:${policy.windowSeconds}:${policy.limit}:${ip}:${request.method ?? 'GET'}:${route}`;
    const result = await this.rateLimits.consume(
      key,
      policy.limit,
      policy.windowSeconds,
    );

    if (!result.allowed) {
      throw new TooManyRequestsException({
        statusCode: 429,
        message: 'Too many requests. Please try again later.',
        retryAfterSeconds: result.retryAfterSeconds,
      });
    }
    return true;
  }
}
