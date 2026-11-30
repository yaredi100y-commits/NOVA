import { Injectable, Logger } from '@nestjs/common';
import { applicationDefault, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { PrismaService } from '../prisma/prisma.service';

type PushPayload = {
  id: string;
  type: string;
  title: string;
  body: string;
  resourceType?: string | null;
  resourceId?: string | null;
};

@Injectable()
export class FcmService {
  private readonly logger = new Logger(FcmService.name);
  private readonly enabled: boolean;

  constructor(private readonly prisma: PrismaService) {
    const projectId = process.env.FIREBASE_PROJECT_ID?.trim();
    this.enabled = Boolean(projectId && process.env.GOOGLE_APPLICATION_CREDENTIALS);
    if (this.enabled && getApps().length === 0) {
      initializeApp({ credential: applicationDefault(), projectId });
    }
    if (!this.enabled) {
      this.logger.warn('FCM is disabled: configure FIREBASE_PROJECT_ID and GOOGLE_APPLICATION_CREDENTIALS.');
    }
  }

  async registerDevice(userId: string, token: string, platform: 'android' | 'ios') {
    await this.prisma.devicePushToken.upsert({
      where: { token },
      create: { userId, token, platform, lastSeenAt: new Date() },
      update: { userId, platform, lastSeenAt: new Date() },
    });
    return { registered: true };
  }

  async unregisterDevice(userId: string, token: string) {
    await this.prisma.devicePushToken.deleteMany({ where: { userId, token } });
    return { unregistered: true };
  }

  async sendToUser(userId: string, notification: PushPayload) {
    if (!this.enabled) return;
    const devices = await this.prisma.devicePushToken.findMany({
      where: { userId }, select: { id: true, token: true },
    });
    if (devices.length === 0) return;

    const results = await Promise.allSettled(devices.map(async (device) => {
      try {
        await getMessaging().send({
          token: device.token,
          notification: { title: notification.title, body: notification.body },
          data: {
            notificationId: notification.id,
            type: notification.type,
            resourceType: notification.resourceType ?? '',
            resourceId: notification.resourceId ?? '',
          },
          android: { priority: 'high', notification: { channelId: 'winna_notifications' } },
        });
      } catch (error) {
        const code = (error as { code?: string }).code;
        if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token') {
          await this.prisma.devicePushToken.deleteMany({ where: { id: device.id } });
          return;
        }
        throw error;
      }
    }));
    const failed = results.filter((result) => result.status === 'rejected').length;
    if (failed > 0) this.logger.warn(`FCM delivery failed for ${failed} device(s).`);
  }
}
