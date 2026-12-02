import { UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { LiveSessionStatus } from '@prisma/client';
import { WebhookReceiver } from 'livekit-server-sdk';
import { PrismaService } from '../prisma/prisma.service';
import { LiveSessionsService } from './live-sessions.service';

const mockReceive = jest.fn();

jest.mock('livekit-server-sdk', () => ({
  AccessToken: jest.fn(),
  RoomServiceClient: jest.fn(),
  WebhookReceiver: jest.fn().mockImplementation(() => ({
    receive: mockReceive,
  })),
}));

describe('LiveSessionsService LiveKit webhook', () => {
  let service: LiveSessionsService;
  let updateMany: jest.Mock;
  let configGet: jest.Mock;

  beforeEach(() => {
    jest.clearAllMocks();
    updateMany = jest.fn().mockResolvedValue({ count: 1 });
    configGet = jest.fn((key: string) => {
      const values: Record<string, string> = {
        LIVEKIT_URL: 'wss://live.example.test',
        LIVEKIT_API_KEY: 'test-api-key',
        LIVEKIT_API_SECRET: 'test-api-secret',
      };
      return values[key];
    });

    service = new LiveSessionsService(
      { liveSession: { updateMany } } as unknown as PrismaService,
      { get: configGet } as unknown as ConfigService,
    );
  });

  it('verifies the webhook and ends the matching live session on room_finished', async () => {
    mockReceive.mockResolvedValue({
      event: 'room_finished',
      room: { name: 'session-123' },
    });

    await expect(
      service.handleWebhook('{"event":"room_finished"}', 'Bearer signed-token'),
    ).resolves.toEqual({ received: true });

    expect(WebhookReceiver).toHaveBeenCalledWith(
      'test-api-key',
      'test-api-secret',
    );
    expect(mockReceive).toHaveBeenCalledWith(
      '{"event":"room_finished"}',
      'Bearer signed-token',
    );
    expect(updateMany).toHaveBeenCalledWith({
      where: { id: 'session-123', status: LiveSessionStatus.LIVE },
      data: {
        status: LiveSessionStatus.ENDED,
        endedAt: expect.any(Date),
      },
    });
  });

  it('rejects a webhook with an invalid signature', async () => {
    mockReceive.mockRejectedValue(new Error('signature mismatch'));

    await expect(
      service.handleWebhook('{"event":"room_finished"}', 'Bearer invalid'),
    ).rejects.toBeInstanceOf(UnauthorizedException);

    expect(updateMany).not.toHaveBeenCalled();
  });

  it('acknowledges other verified events without changing the session', async () => {
    mockReceive.mockResolvedValue({ event: 'participant_left' });

    await expect(
      service.handleWebhook('{"event":"participant_left"}', 'Bearer signed-token'),
    ).resolves.toEqual({ received: true });

    expect(updateMany).not.toHaveBeenCalled();
  });

  it('does not update a session when room_finished has no room name', async () => {
    mockReceive.mockResolvedValue({ event: 'room_finished', room: {} });

    await expect(
      service.handleWebhook('{"event":"room_finished"}', 'Bearer signed-token'),
    ).resolves.toEqual({ received: true });

    expect(updateMany).not.toHaveBeenCalled();
  });

  it('fails closed when LiveKit webhook credentials are missing', async () => {
    configGet.mockReturnValue(undefined);

    await expect(
      service.handleWebhook('{"event":"room_finished"}', 'Bearer signed-token'),
    ).rejects.toThrow('Live streaming is not configured');

    expect(mockReceive).not.toHaveBeenCalled();
    expect(updateMany).not.toHaveBeenCalled();
  });
});
