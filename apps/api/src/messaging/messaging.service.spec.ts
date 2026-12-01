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
  };
  const media = { createMessageAttachmentDownloadUrl: jest.fn() };
  const notifications = { create: jest.fn() };
  let service: MessagingService;

  beforeEach(() => {
    jest.clearAllMocks();
    prisma.block.findFirst.mockResolvedValue(null);
    service = new MessagingService(prisma as never, media as never, notifications as never);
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
