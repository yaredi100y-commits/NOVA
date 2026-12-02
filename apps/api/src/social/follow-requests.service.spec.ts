import { ConflictException, ForbiddenException, NotFoundException } from '@nestjs/common';
import { FollowRequestStatus } from '@prisma/client';
import { FollowRequestsService } from './follow-requests.service';

describe('FollowRequestsService follow state', () => {
  let service: FollowRequestsService;
  let prisma: any;
  let notifications: any;

  beforeEach(() => {
    prisma = {
      block: { findFirst: jest.fn().mockResolvedValue(null) },
      user: { findFirst: jest.fn() },
      followRequest: {
        findUnique: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
      },
    };
    notifications = { create: jest.fn().mockResolvedValue(undefined) };
    service = new FollowRequestsService(prisma, notifications);
  });

  it('returns SELF without querying a follow relationship for the owner', async () => {
    await expect(service.followStatus('user-1', 'user-1')).resolves.toEqual({
      status: 'SELF',
      isFollowing: false,
    });
    expect(prisma.followRequest.findUnique).not.toHaveBeenCalled();
  });

  it('returns UNAVAILABLE when either user has blocked the other', async () => {
    prisma.block.findFirst.mockResolvedValue({ id: 'block-1' });

    await expect(service.followStatus('viewer-1', 'creator-1')).resolves.toEqual({
      status: 'UNAVAILABLE',
      isFollowing: false,
    });
    expect(prisma.followRequest.findUnique).not.toHaveBeenCalled();
  });

  it.each([
    [FollowRequestStatus.PENDING, false],
    [FollowRequestStatus.ACCEPTED, true],
    [null, false],
  ])('maps relation %s to the correct Watch follow state', async (status, isFollowing) => {
    prisma.followRequest.findUnique.mockResolvedValue(status ? { status } : null);

    await expect(service.followStatus('viewer-1', 'creator-1')).resolves.toEqual({
      status: status ?? 'NONE',
      isFollowing,
    });
    expect(prisma.followRequest.findUnique).toHaveBeenCalledWith({
      where: { senderId_recipientId: { senderId: 'viewer-1', recipientId: 'creator-1' } },
      select: { status: true },
    });
  });
});

describe('FollowRequestsService follow creation', () => {
  let service: FollowRequestsService;
  let prisma: any;
  let notifications: any;

  beforeEach(() => {
    prisma = {
      block: { findFirst: jest.fn().mockResolvedValue(null) },
      user: { findFirst: jest.fn() },
      followRequest: {
        findUnique: jest.fn().mockResolvedValue(null),
        create: jest.fn().mockImplementation(({ data }) => Promise.resolve({
          id: 'request-1',
          status: data.status,
          createdAt: new Date('2026-01-01T00:00:00.000Z'),
        })),
      },
    };
    notifications = { create: jest.fn().mockResolvedValue(undefined) };
    service = new FollowRequestsService(prisma, notifications);
  });

  it('creates an accepted follow for a public profile', async () => {
    prisma.user.findFirst.mockResolvedValue({
      id: 'creator-1',
      profile: { isPrivate: false },
    });

    const result = await service.follow('viewer-1', 'creator-1');

    expect(result.status).toBe(FollowRequestStatus.ACCEPTED);
    expect(prisma.followRequest.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({
        senderId: 'viewer-1',
        recipientId: 'creator-1',
        status: FollowRequestStatus.ACCEPTED,
      }),
    }));
    expect(notifications.create).toHaveBeenCalledWith(expect.objectContaining({
      recipientId: 'creator-1',
      type: 'FOLLOWED',
    }));
  });

  it('creates a pending request for a private profile', async () => {
    prisma.user.findFirst.mockResolvedValue({
      id: 'creator-1',
      profile: { isPrivate: true },
    });

    const result = await service.follow('viewer-1', 'creator-1');

    expect(result.status).toBe(FollowRequestStatus.PENDING);
    expect(prisma.followRequest.create).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({
        senderId: 'viewer-1',
        recipientId: 'creator-1',
        status: FollowRequestStatus.PENDING,
      }),
    }));
    expect(notifications.create).toHaveBeenCalledWith(expect.objectContaining({
      recipientId: 'creator-1',
      type: 'FOLLOW_REQUEST',
    }));
  });

  it('rejects following your own profile', async () => {
    await expect(service.follow('user-1', 'user-1')).rejects.toBeInstanceOf(ConflictException);
    expect(prisma.user.findFirst).not.toHaveBeenCalled();
  });

  it('rejects a blocked follow action', async () => {
    prisma.user.findFirst.mockResolvedValue({
      id: 'creator-1',
      profile: { isPrivate: false },
    });
    prisma.block.findFirst.mockResolvedValue({ id: 'block-1' });

    await expect(service.follow('viewer-1', 'creator-1')).rejects.toBeInstanceOf(ForbiddenException);
    expect(prisma.followRequest.create).not.toHaveBeenCalled();
  });

  it('rejects a target without an active profile', async () => {
    prisma.user.findFirst.mockResolvedValue(null);

    await expect(service.follow('viewer-1', 'missing-creator')).rejects.toBeInstanceOf(NotFoundException);
    expect(prisma.followRequest.create).not.toHaveBeenCalled();
  });
});
