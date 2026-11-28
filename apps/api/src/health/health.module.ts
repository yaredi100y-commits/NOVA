import { Module } from '@nestjs/common';
import { HealthController } from './health.controller';
import { HttpMetricsService } from './http-metrics.service';

@Module({
  controllers: [HealthController],
  providers: [HttpMetricsService],
  exports: [HttpMetricsService],
})
export class HealthModule {}