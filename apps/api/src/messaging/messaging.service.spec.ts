import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { MessagingService } from './messaging.service';

describe('MessagingService', () => {
  const prisma = {
    block: { findFirst: jest.fn() },
    profile: { findFirst: jest.fn(), findMany: jest.fn() },
    conversation: { upsert: jest.fn(), create: jest.fn(), findMany: jest.fn(), findFirst: jest.fn(), update: jest.fn() },
    conversationParticipant: { findUnique: jest.fn(), findMany: jest.fn(), updateMany: jest.fn() },
    directMessage: { findMany: jest.fn(), findFirst: jest.fn(), count: jest.fn(), create: jest.fn() },
    messageReceipt: { updateMany: jest.fn() },
    mediaAsset: { findMany: jest.fn() },
    userPresence: {
      findUnique: jest.fn(),
      upsert: jest.fn(),
      updateMany: jest.fn(),
      findMany: jest.fn(),
    },
  };
  const media = { createMessageAttachmentDownloadUrl: jest.fn() };
  const notifications = { create: jest.fn(), publishPresenceEvent: jest.fn().mockResolvedValue(undefined) };
  let service: MessagingService;

  beforeEach(() => {
    jest.clearAllMocks();
    prisma.block.findFirst.mockResolvedValue(null);
    prisma.userPresence.findMany.mockResolvedValue([]);
    prisma.userPresence.updateMany.mockResolvedValue({ count: 0 });
    service = new MessagingService(prisma as never, media as never, notifications as never);
  });


  it('publishes online only when a heartbeat transitions a user from offline', async () => {
    prisma.userPresence.findUnique.mockResolvedValue({ isOnline: false, lastSeenAt: new Date(Date.now() - 120000) });
    prisma.userPresence.upsert.mockImplementation(async (args: any) => ({ lastSeenAt: args.create.lastSeenAt }));

    await expect(service.heartbeat('user-a')).resolves.toEqual(expect.objectContaining({ isOnline: true }));
    expect(prisma.userPresence.upsert).toHaveBeenCalledWith(expect.objectContaining({
      create: expect.objectContaining({ userId: 'user-a', isOnline: true }),
      update: expect.objectContaining({ isOnline: true }),
    }));
    expect(notifications.publishPresenceEvent).toHaveBeenCalledWith(expect.objectContaining({
      userId: 'user-a', isOnline: true,
    }));
  });

  it('publishes offline once when the user explicitly goes offline', async () => {
    prisma.userPresence.updateMany.mockResolvedValueOnce({ count: 1 }).mockResolvedValueOnce({ count: 0 });

    await expect(service.goOffline('user-a')).resolves.toEqual({ isOnline: false });
    await service.goOffline('user-a');

    expect(prisma.userPresence.updateMany).toHaveBeenCalledWith({
      where: { userId: 'user-a', isOnline: true },
      data: { isOnline: false },
    });
    expect(notifications.publishPresenceEvent).toHaveBeenCalledTimes(1);
    expect(notifications.publishPresenceEvent).toHaveBeenCalledWith(expect.objectContaining({
      userId: 'user-a', isOnline: false,
    }));
  });

  it('expires stale online users and emits offline only when its conditional update wins', async () => {
    const staleAt = new Date(Date.now() - 120000);
    prisma.userPresence.findMany.mockResolvedValue([
      { userId: 'stale-user', lastSeenAt: staleAt },
      { userId: 'recent-heartbeat-user', lastSeenAt: staleAt },
    ]);
    prisma.userPresence.updateMany
      .mockResolvedValueOnce({ count: 1 })
      .mockResolvedValueOnce({ count: 0 });

    await (service as any).expireStalePresence();

    expect(prisma.userPresence.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { isOnline: true, lastSeenAt: { lte: expect.any(Date) } },
      take: 500,
    }));
    expect(prisma.userPresence.updateMany).toHaveBeenNthCalledWith(1, {
      where: { userId: 'stale-user', isOnline: true, lastSeenAt: staleAt },
      data: { isOnline: false },
    });
    expect(notifications.publishPresenceEvent).toHaveBeenCalledTimes(1);
    expect(notifications.publishPresenceEvent).toHaveBeenCalledWith(expect.objectContaining({
      userId: 'stale-user', isOnline: false,
    }));
  });

  it('creates or reuses a direct conversation using a stable participant key', async () => {
    prisma.profile.findFirst.mockResolvedValue({ userId: 'user-b' });
    prisma.conversation.upsert.mockResolvedValue({ id: 'conversation-1' });

    await expect(service.startConversation('user-a', '@Friend_One')).resolves.toEqual({
      conversationId: 'conversation-1',
    });
    expect(prisma.profile.findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: { usernameNormalized: 'friend_one', user: { status: 'ACTIVE', deletedAt: null } },
    }));
    expect(prisma.conversation.upsert).toHaveBeenCalledWith(expect.objectContaining({
      where: { directKey: 'user-a:user-b' },
    }));
  });

  it('does not start a conversation when either user has blocked the other', async () => {
    prisma.profile.findFirst.mockResolvedValue({ userId: 'user-b' });
    prisma.block.findFirst.mockResolvedValue({ id: 'block-1' });

    await expect(service.startConversation('user-a', 'friend')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.conversation.upsert).not.toHaveBeenCalled();
  });

  it('does not expose messages to a user who is not a participant', async () => {
    prisma.conversationParticipant.findUnique.mockResolvedValue(null);

    await expect(service.listMessages('outsider', 'conversation-1')).rejects.toBeInstanceOf(NotFoundException);
    expect(prisma.directMessage.findMany).not.toHaveBeenCalled();
  });

  it('rejects messages from regular group members when admins-only messaging is enabled', async () => {
    prisma.conversation.findFirst.mockResolvedValue({
      type: 'GROUP',
      membersCanSendMessages: false,
      participants: [{ userId: 'user-a', role: 'MEMBER' }, { userId: 'user-b', role: 'ADMIN' }],
    });

    await expect(service.sendMessage('user-a', 'group-1', 'Hello'))
      .rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.directMessage.create).not.toHaveBeenCalled();
  });

  it('rejects sending a message when the recipient has blocked the sender', async () => {
    prisma.conversation.findFirst.mockResolvedValue({
      type: 'DIRECT', participants: [{ userId: 'user-a' }, { userId: 'user-b' }],
    });
    prisma.block.findFirst.mockResolvedValue({ id: 'block-2' });

    await expect(service.sendMessage('user-a', 'conversation-1', 'Hello'))
      .rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.directMessage.create).not.toHaveBeenCalled();
  });

  it('creates a group conversation with the creator and resolved usernames', async () => {
    prisma.profile.findMany.mockResolvedValue([{ userId: 'user-b' }, { userId: 'user-c' }]);
    prisma.conversation.create.mockResolvedValue({ id: 'group-1' });

    await expect(service.createGroupConversation('user-a', 'Music Team', ['friend_b', 'friend_c']))
      .resolves.toEqual({ conversationId: 'group-1' });
    expect(prisma.conversation.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({
        type: 'GROUP',
        title: 'Music Team',
        participants: { create: [{ userId: 'user-a', role: 'ADMIN' }, { userId: 'user-b', role: 'MEMBER' }, { userId: 'user-c', role: 'MEMBER' }] },
      }),
    }));
  });

  it('rejects group creation if one of the requested users is missing', async () => {
    prisma.profile.findMany.mockResolvedValue([{ userId: 'user-b' }]);
    await expect(service.createGroupConversation('user-a', 'Music Team', ['friend_b', 'friend_c']))
      .rejects.toBeInstanceOf(NotFoundException);
    expect(prisma.conversation.create).not.toHaveBeenCalled();
  });
});
