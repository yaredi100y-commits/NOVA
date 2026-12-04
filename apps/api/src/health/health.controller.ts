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
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import { HttpMetricsService } from './http-metrics.service';

@Controller({ path: 'health', version: '1' })
export class HealthController implements OnModuleDestroy {
  private readonly redis: Redis;

  constructor(
    private readonly prisma: PrismaService,
    private readonly metrics: HttpMetricsService,
    @InjectQueue('transactional-email') private readonly emailQueue: Queue,
    @InjectQueue('media-processing') private readonly mediaQueue: Queue,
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
      service: 'winna-api',
      timestamp: new Date().toISOString(),
    };
  }

  @SkipRateLimit()
  @Get('live')
  getLiveness() {
    return {
      status: 'ok',
      service: 'winna-api',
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
        { status: 'not_ready', service: 'winna-api', checks },
        HttpStatus.SERVICE_UNAVAILABLE,
      );
    }

    return { status: 'ready', service: 'winna-api', checks };
  }

  @SkipRateLimit()
  @Get('metrics')
  @Header('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
  async getMetrics(): Promise<string> {
    const memory = process.memoryUsage();
    const processMetrics = [
      '# HELP winna_process_uptime_seconds Process uptime in seconds',
      '# TYPE winna_process_uptime_seconds gauge',
      `winna_process_uptime_seconds{service="winna-api"} ${process.uptime()}`,
      '# HELP winna_process_resident_memory_bytes Resident memory in bytes',
      '# TYPE winna_process_resident_memory_bytes gauge',
      `winna_process_resident_memory_bytes{service="winna-api"} ${memory.rss}`,
      '# HELP winna_process_heap_used_bytes Node.js heap used in bytes',
      '# TYPE winna_process_heap_used_bytes gauge',
      `winna_process_heap_used_bytes{service="winna-api"} ${memory.heapUsed}`,
    ];
    const queueMetrics = [
      '# HELP winna_bullmq_queue_available Whether a BullMQ queue can be queried',
      '# TYPE winna_bullmq_queue_available gauge',
      '# HELP winna_bullmq_jobs Number of jobs by queue and state',
      '# TYPE winna_bullmq_jobs gauge',
    ];
    for (const [name, queue] of [
      ['transactional-email', this.emailQueue],
      ['media-processing', this.mediaQueue],
    ] as const) {
      try {
        const counts = await queue.getJobCounts('waiting', 'active', 'completed', 'failed', 'delayed', 'paused');
        queueMetrics.push(`winna_bullmq_queue_available{queue="${name}"} 1`);
        for (const [state, count] of Object.entries(counts)) {
          queueMetrics.push(`winna_bullmq_jobs{queue="${name}",state="${state}"} ${count}`);
        }
      } catch {
        queueMetrics.push(`winna_bullmq_queue_available{queue="${name}"} 0`);
      }
    }
    return processMetrics.concat(queueMetrics, this.metrics.render().trimEnd().split(String.fromCharCode(10))).join(String.fromCharCode(10)) + String.fromCharCode(10);
  }

  async onModuleDestroy(): Promise<void> {
    if (this.redis.status === 'wait') {
      this.redis.disconnect();
      return;
    }
    await this.redis.quit();
  }
}
