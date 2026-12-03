import { Module } from '@nestjs/common';
import { BullModule } from '@nestjs/bullmq';
import { AuthModule } from '../auth/auth.module';
import { MediaController } from './media.controller';
import { MediaStorageService } from './media-storage.service';
import { OBJECT_STORAGE_PROVIDER } from './object-storage.provider';
import { S3ObjectStorageProvider } from './s3-object-storage.provider';

@Module({
  imports: [AuthModule, BullModule.registerQueue({ name: 'media-processing' })],
  controllers: [MediaController],
  providers: [
    S3ObjectStorageProvider,
    { provide: OBJECT_STORAGE_PROVIDER, useExisting: S3ObjectStorageProvider },
    MediaStorageService,
  ],
  exports: [MediaStorageService],
})
export class MediaModule {}
