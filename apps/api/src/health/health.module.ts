import { Module } from '@nestjs/common';
import { HealthController } from './health.controller';
import { HttpMetricsService } from './http-metrics.service';
import { BullModule } from '@nestjs/bullmq';

@Module({
  imports: [BullModule.registerQueue({ name: 'transactional-email' }, { name: 'media-processing' })],
  controllers: [HealthController],
  providers: [HttpMetricsService],
  exports: [HttpMetricsService],
})
export class HealthModule {}