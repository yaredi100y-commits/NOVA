import {
  Injectable,
  OnModuleDestroy,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import Redis from 'ioredis';

const INCREMENT_WINDOW_SCRIPT = `
local current = redis.call('INCR', KEYS[1])
if current == 1 then
  redis.call('PEXPIRE', KEYS[1], ARGV[1])
end
local ttl = redis.call('PTTL', KEYS[1])
return { current, ttl }
`;

@Injectable()
export class RateLimitService implements OnModuleDestroy {
  private readonly redis: Redis;

  constructor(config: ConfigService) {
    this.redis = new Redis(
      config.get<string>('REDIS_URL') ?? 'redis://localhost:6379',
      {
        maxRetriesPerRequest: 1,
        enableReadyCheck: true,
        lazyConnect: false,
      },
    );
  }

  async consume(key: string, limit: number, windowSeconds: number) {
    try {
      const result = (await this.redis.eval(
        INCREMENT_WINDOW_SCRIPT,
        1,
        key,
        String(windowSeconds * 1000),
      )) as [number, number];
      const count = Number(result[0]);
      const ttlMs = Math.max(0, Number(result[1]));
      return {
        allowed: count <= limit,
        limit,
        remaining: Math.max(0, limit - count),
        retryAfterSeconds: Math.max(1, Math.ceil(ttlMs / 1000)),
      };
    } catch {
      // Fail closed: API traffic must not bypass protection when Redis is unavailable.
      throw new ServiceUnavailableException('Request protection is temporarily unavailable');
    }
  }

  async onModuleDestroy() {
    await this.redis.quit();
  }
}
