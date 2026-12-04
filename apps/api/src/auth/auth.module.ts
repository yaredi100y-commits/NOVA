import { forwardRef, Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { BullModule } from '@nestjs/bullmq';
import { AuthController } from './auth.controller';
import { SecurityModule } from '../security/security.module';
import { AuthService } from './auth.service';
import { EmailDeliveryService } from './email-delivery.service';
import { JwtAuthGuard } from './guards/jwt-auth.guard';
import { RolesGuard } from './guards/roles.guard';
import { NotificationsModule } from '../notifications/notifications.module';
import { AccountDeletionProcessor } from './account-deletion.processor';

@Module({
  imports: [
    ConfigModule,
    SecurityModule,
    forwardRef(() => NotificationsModule),
    JwtModule.register({}),
    BullModule.registerQueue({ name: 'transactional-email' }),
    BullModule.registerQueue({ name: 'account-deletion' }),
  ],
  controllers: [AuthController],
  providers: [AuthService, EmailDeliveryService, JwtAuthGuard, RolesGuard, AccountDeletionProcessor],
  exports: [AuthService, JwtAuthGuard, RolesGuard, JwtModule],
})
export class AuthModule {}