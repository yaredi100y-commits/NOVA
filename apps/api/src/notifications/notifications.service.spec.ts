import { NotificationsService } from './notifications.service';

describe('NotificationsService notification preferences', () => {
  const prisma = {
    mute: { findUnique: jest.fn() },
    notification: { create: jest.fn() },
    notificationPreference: {
      findUnique: jest.fn(),
      upsert: jest.fn(),
    },
  };
  const fcm = { sendToUser: jest.fn() };
  let service: NotificationsService;

  beforeEach(() => {
    jest.clearAllMocks();
    prisma.mute.findUnique.mockResolvedValue(null);
    prisma.notification.create.mockResolvedValue({
      id: 'notification-1',
      type: 'FOLLOWED',
      title: 'New follower',
      body: 'Someone followed you',
      resourceType: 'USER',
      resourceId: 'actor-1',
      createdAt: new Date('2026-12-01T12:00:00.000Z'),
    });
    prisma.notificationPreference.findUnique.mockResolvedValue(null);
    fcm.sendToUser.mockResolvedValue(undefined);
    service = new NotificationsService(prisma as never, fcm as never);
  });

  it('defaults all push categories to enabled when no preference row exists', async () => {
    await expect(service.getPreferences('user-1')).resolves.toEqual({
      pushSocial: true,
      pushMessages: true,
      pushSystem: true,
    });
  });

  it('upserts only the preference values supplied by the user', async () => {
    prisma.notificationPreference.upsert.mockResolvedValue({
      pushSocial: false,
      pushMessages: true,
      pushSystem: true,
    });

    await service.updatePreferences('user-1', { pushSocial: false });

    expect(prisma.notificationPreference.upsert).toHaveBeenCalledWith({
      where: { userId: 'user-1' },
      create: { userId: 'user-1', pushSocial: false },
      update: { pushSocial: false },
      select: { pushSocial: true, pushMessages: true, pushSystem: true },
    });
  });

  it('keeps the in-app notification when social push alerts are disabled', async () => {
    prisma.notificationPreference.findUnique.mockResolvedValue({
      pushSocial: false,
      pushMessages: true,
      pushSystem: true,
    });

    const notification = await service.create({
      recipientId: 'user-1',
      actorId: 'actor-1',
      type: 'FOLLOWED',
      title: 'New follower',
      body: 'Someone followed you',
      resourceType: 'USER',
      resourceId: 'actor-1',
    });

    expect(notification).toMatchObject({ id: 'notification-1' });
    expect(prisma.notification.create).toHaveBeenCalledTimes(1);
    expect(fcm.sendToUser).not.toHaveBeenCalled();
  });

  it('does not send message push alerts when the message category is disabled', async () => {
    prisma.notificationPreference.findUnique.mockResolvedValue({
      pushSocial: true,
      pushMessages: false,
      pushSystem: true,
    });

    await service.create({
      recipientId: 'user-1',
      type: 'SYSTEM',
      title: 'New message',
      body: 'You have a message',
      resourceType: 'MESSAGE',
      resourceId: 'conversation-1',
    });

    expect(prisma.notification.create).toHaveBeenCalledTimes(1);
    expect(fcm.sendToUser).not.toHaveBeenCalled();
  });

  it('does not send system push alerts when system updates are disabled', async () => {
    prisma.notificationPreference.findUnique.mockResolvedValue({
      pushSocial: true,
      pushMessages: true,
      pushSystem: false,
    });

    await service.create({
      recipientId: 'user-1',
      type: 'SYSTEM',
      title: 'Service update',
      body: 'A service update is available',
      resourceType: 'SYSTEM_ANNOUNCEMENT',
    });

    expect(prisma.notification.create).toHaveBeenCalledTimes(1);
    expect(fcm.sendToUser).not.toHaveBeenCalled();
  });

  it('always sends critical security alerts even when all push categories are disabled', async () => {
    prisma.notificationPreference.findUnique.mockResolvedValue({
      pushSocial: false,
      pushMessages: false,
      pushSystem: false,
    });

    await service.create({
      recipientId: 'user-1',
      type: 'SYSTEM',
      title: 'Security alert',
      body: 'Your password was changed',
      resourceType: 'SECURITY',
    });

    expect(prisma.notification.create).toHaveBeenCalledTimes(1);
    expect(fcm.sendToUser).toHaveBeenCalledWith('user-1', expect.objectContaining({
      id: 'notification-1',
    }));
  });
});
