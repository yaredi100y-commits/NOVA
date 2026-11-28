import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { RateLimitGuard } from './rate-limit.guard';
import { RateLimitService } from './rate-limit.service';
import { SecurityAuditService } from './security-audit.service';
import { HealthModule } from '../health/health.module';

@Module({
  imports: [HealthModule],
  providers: [
    RateLimitService,
    SecurityAuditService,
    {
      provide: APP_GUARD,
      useClass: RateLimitGuard,
    },
  ],
  exports: [RateLimitService, SecurityAuditService, HealthModule],
})
export class SecurityModule {}
