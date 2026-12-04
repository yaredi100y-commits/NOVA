import { Injectable, NotFoundException } from '@nestjs/common';
import { AccountType } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

const COMMON_FEATURES = [
  'HOME', 'WATCH', 'INBOX', 'POSTS', 'STORIES', 'PROMOTE', 'WALLET_COINS',
  'ACCOUNT_SECURITY', 'SUPPORT',
] as const;

const ACCOUNT_FEATURES: Record<AccountType, readonly string[]> = {
  PERSONAL: ['PERSONAL_PROFILE', 'FRIENDS', 'SAVED_CONTENT'],
  ARTIST: ['ARTIST_DASHBOARD', 'MUSIC_PORTFOLIO', 'MUSIC_RELEASES', 'FAN_INSIGHTS', 'GIFT_REPORTS'],
  CREATOR: ['CREATOR_DASHBOARD', 'CONTENT_ANALYTICS', 'AUDIENCE_INSIGHTS', 'COLLABORATIONS', 'GIFT_REPORTS'],
  BUSINESS: ['BUSINESS_PROFILE', 'PRODUCTS_SERVICES', 'BUSINESS_ANALYTICS', 'CUSTOMER_CONTACTS'],
};

@Injectable()
export class AccountPermissionsService {
  constructor(private readonly prisma: PrismaService) {}

  async getMyPermissions(userId: string) {
    const profile = await this.prisma.profile.findUnique({
      where: { userId },
      select: { accountType: true },
    });
    if (!profile) throw new NotFoundException('Profile not found');

    return {
      accountType: profile.accountType,
      commonFeatures: [...COMMON_FEATURES],
      exclusiveFeatures: [...ACCOUNT_FEATURES[profile.accountType]],
      features: [...COMMON_FEATURES, ...ACCOUNT_FEATURES[profile.accountType]],
    };
  }
}
