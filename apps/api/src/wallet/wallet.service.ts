import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

@Injectable()
export class WalletService {
  constructor(private readonly prisma: PrismaService) {}

  private async getActiveWallet(userId: string) {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: { id: true },
    });
    if (!user) throw new NotFoundException('Active WINNA account not found');

    return this.prisma.walletAccount.upsert({
      where: { userId },
      create: { userId, balance: 0 },
      update: {},
      select: { id: true, balance: true, createdAt: true, updatedAt: true },
    });
  }

  async getWallet(userId: string) {
    const wallet = await this.getActiveWallet(userId);
    return {
      balance: wallet.balance,
      currency: 'COINS',
      updatedAt: wallet.updatedAt,
    };
  }

  async listTransactions(userId: string, rawLimit?: string) {
    const wallet = await this.getActiveWallet(userId);
    const parsed = rawLimit === undefined ? 30 : Number(rawLimit);
    const take = Number.isInteger(parsed) ? Math.min(Math.max(parsed, 1), 100) : 30;
    const entries = await this.prisma.coinTransaction.findMany({
      where: { walletId: wallet.id },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take,
      select: {
        id: true,
        type: true,
        amount: true,
        balanceAfter: true,
        referenceId: true,
        description: true,
        createdAt: true,
      },
    });
    return entries;
  }
}
