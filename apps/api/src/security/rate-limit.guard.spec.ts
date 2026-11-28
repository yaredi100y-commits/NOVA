import { ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { RateLimitGuard } from './rate-limit.guard';
import { RATE_LIMIT_METADATA, SKIP_RATE_LIMIT_METADATA } from './rate-limit.constants';
import { RateLimitService } from './rate-limit.service';

describe('RateLimitGuard', () => {
  const reflector = {
    getAllAndOverride: jest.fn(),
  } as unknown as Reflector;
  const securityAudit = {
    record: jest.fn().mockResolvedValue(undefined),
  };
  const securityMetrics = {
    recordSecurityEvent: jest.fn(),
  };
  const rateLimits = {
    consume: jest.fn(),
  } as unknown as RateLimitService;
  let guard: RateLimitGuard;

  const context = (request: Record<string, unknown> = {}) =>
    ({
      getHandler: () => jest.fn(),
      getClass: () => class TestController {},
      switchToHttp: () => ({ getRequest: () => request }),
    }) as unknown as ExecutionContext;

  beforeEach(() => {
    jest.clearAllMocks();
    guard = new RateLimitGuard(reflector, rateLimits, securityMetrics as any, securityAudit as any);
  });

  it('allows a request while the shared Redis counter is within its limit', async () => {
    (reflector.getAllAndOverride as jest.Mock)
      .mockReturnValueOnce(false)
      .mockReturnValueOnce({ limit: 20, windowSeconds: 60 });
    (rateLimits.consume as jest.Mock).mockResolvedValue({
      allowed: true,
      limit: 20,
      remaining: 19,
      retryAfterSeconds: 60,
    });

    await expect(
      guard.canActivate(context({ ip: '192.0.2.10', method: 'POST', route: { path: '/auth/register' } })),
    ).resolves.toBe(true);
    expect(rateLimits.consume).toHaveBeenCalledWith(
      expect.stringContaining('192.0.2.10'),
      20,
      60,
    );
  });

  it('rejects requests over the configured limit with HTTP 429', async () => {
    (reflector.getAllAndOverride as jest.Mock)
      .mockReturnValueOnce(false)
      .mockReturnValueOnce({ limit: 1, windowSeconds: 60 });
    (rateLimits.consume as jest.Mock).mockResolvedValue({
      allowed: false,
      limit: 1,
      remaining: 0,
      retryAfterSeconds: 42,
    });

    await expect(guard.canActivate(context({ ip: '192.0.2.10' }))).rejects.toMatchObject({ status: 429 });
    expect(securityMetrics.recordSecurityEvent).toHaveBeenCalledWith('rate_limit_block', 'ip_bucket');
    expect(securityAudit.record).toHaveBeenCalledWith({ eventType: 'security.rate_limit.blocked', outcome: 'DENIED', reason: 'ip_bucket' });
  });

  it('skips rate limiting for explicitly exempt health checks', async () => {
    (reflector.getAllAndOverride as jest.Mock).mockReturnValueOnce(true);

    await expect(guard.canActivate(context())).resolves.toBe(true);
    expect(rateLimits.consume).not.toHaveBeenCalled();
  });
});
