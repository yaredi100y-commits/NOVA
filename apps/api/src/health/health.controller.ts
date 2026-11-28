import {
  Controller,
  Get,
  Header,
  HttpException,
  HttpStatus,
  OnModuleDestroy,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { SkipRateLimit } from '../security/rate-limit.decorator';
import { PrismaService } from '../prisma/prisma.service';
import Redis from 'ioredis';
import { HttpMetricsService } from './http-metrics.service';

@Controller({ path: 'health', version: '1' })
export class HealthController implements OnModuleDestroy {
  private readonly redis: Redis;

  constructor(
    private readonly prisma: PrismaService,
    private readonly metrics: HttpMetricsService,
    config: ConfigService,
  ) {
    this.redis = new Redis(config.get<string>('REDIS_URL') ?? 'redis://localhost:6379', {
      lazyConnect: true,
      maxRetriesPerRequest: 1,
      enableOfflineQueue: false,
    });
  }

  @SkipRateLimit()
  @Get()
  getHealth() {
    return {
      status: 'ok',
      service: 'nova-api',
      timestamp: new Date().toISOString(),
    };
  }

  @SkipRateLimit()
  @Get('live')
  getLiveness() {
    return {
      status: 'ok',
      service: 'nova-api',
      uptime_seconds: Math.floor(process.uptime()),
    };
  }

  @SkipRateLimit()
  @Get('ready')
  async getReadiness() {
    const checks: Record<string, 'ok' | 'error'> = {
      database: 'error',
      redis: 'error',
    };

    try {
      await this.prisma.$queryRawUnsafe('SELECT 1');
      checks.database = 'ok';
    } catch {
      // Do not expose internal dependency errors in the public response.
    }

    try {
      await this.redis.ping();
      checks.redis = 'ok';
    } catch {
      // Do not expose internal dependency errors in the public response.
    }

    const ready = Object.values(checks).every((status) => status === 'ok');
    if (!ready) {
      throw new HttpException(
        { status: 'not_ready', service: 'nova-api', checks },
        HttpStatus.SERVICE_UNAVAILABLE,
      );
    }

    return { status: 'ready', service: 'nova-api', checks };
  }

  @SkipRateLimit()
  @Get('metrics')
  @Header('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
  getMetrics(): string {
    const memory = process.memoryUsage();
    const processMetrics = [
      '# HELP nova_process_uptime_seconds Process uptime in seconds',
      '# TYPE nova_process_uptime_seconds gauge',
      `nova_process_uptime_seconds{service="nova-api"} ${process.uptime()}`,
      '# HELP nova_process_resident_memory_bytes Resident memory in bytes',
      '# TYPE nova_process_resident_memory_bytes gauge',
      `nova_process_resident_memory_bytes{service="nova-api"} ${memory.rss}`,
      '# HELP nova_process_heap_used_bytes Node.js heap used in bytes',
      '# TYPE nova_process_heap_used_bytes gauge',
      `nova_process_heap_used_bytes{service="nova-api"} ${memory.heapUsed}`,
    ];
    return processMetrics.concat(this.metrics.render().trimEnd().split(String.fromCharCode(10))).join(String.fromCharCode(10)) + String.fromCharCode(10);
  }

  async onModuleDestroy(): Promise<void> {
    if (this.redis.status === 'wait') {
      this.redis.disconnect();
      return;
    }
    await this.redis.quit();
  }
}
