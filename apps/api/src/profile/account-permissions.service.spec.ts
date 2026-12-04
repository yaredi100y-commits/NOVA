import { NotFoundException } from '@nestjs/common';
import { AccountPermissionsService } from './account-permissions.service';

describe('AccountPermissionsService', () => {
  const prisma = { profile: { findUnique: jest.fn() } };
  let service: AccountPermissionsService;

  beforeEach(() => {
    jest.clearAllMocks();
    service = new AccountPermissionsService(prisma as never);
  });

  it.each([
    ['PERSONAL', 'PERSONAL_PROFILE'],
    ['ARTIST', 'MUSIC_PORTFOLIO'],
    ['CREATOR', 'CREATOR_DASHBOARD'],
    ['BUSINESS', 'BUSINESS_PROFILE'],
  ])('returns common and exclusive features for %s', async (accountType, exclusiveFeature) => {
    prisma.profile.findUnique.mockResolvedValue({ accountType });

    const result = await service.getMyPermissions('user-1');

    expect(result.accountType).toBe(accountType);
    expect(result.commonFeatures).toContain('PROMOTE');
    expect(result.commonFeatures).toContain('WALLET_COINS');
    expect(result.exclusiveFeatures).toContain(exclusiveFeature);
    expect(result.features).toContain('INBOX');
  });

  it('does not return permissions when the profile is missing', async () => {
    prisma.profile.findUnique.mockResolvedValue(null);
    await expect(service.getMyPermissions('missing')).rejects.toBeInstanceOf(NotFoundException);
  });
});
