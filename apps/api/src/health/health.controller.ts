import { Controller, Get } from '@nestjs/common';
import { SkipRateLimit } from '../security/rate-limit.decorator';

@Controller({ path: 'health', version: '1' })
export class HealthController {
  @SkipRateLimit()
  @Get()
  getHealth() {
    return {
      status: 'ok',
      service: 'nova-api',
      timestamp: new Date().toISOString(),
    };
  }
}