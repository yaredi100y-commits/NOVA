import { ForbiddenException, NotFoundException } from '@nestjs/common';
import { MessagingService } from './messaging.service';

describe('MessagingService', () => {
  const prisma = {
    block: { findFirst: jest.fn() },
    profile: { findFirst: jest.fn() },
    conversation: { upsert: jest.fn(), findMany: jest.fn(), update: jest.fn() },
    conversationParticipant: { findUnique: jest.fn(), findMany: jest.fn(), updateMany: jest.fn() },
    directMessage: { findMany: jest.fn(), create: jest.fn() },
  };
  let service: MessagingService;

  beforeEach(() => {
    jest.clearAllMocks();
    prisma.block.findFirst.mockResolvedValue(null);
    service = new MessagingService(prisma as never);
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

  it('rejects sending a message when the recipient has blocked the sender', async () => {
    prisma.conversationParticipant.findMany.mockResolvedValue([
      { userId: 'user-a' },
      { userId: 'user-b' },
    ]);
    prisma.block.findFirst.mockResolvedValue({ id: 'block-2' });

    await expect(service.sendMessage('user-a', 'conversation-1', 'Hello'))
      .rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.directMessage.create).not.toHaveBeenCalled();
  });
});
