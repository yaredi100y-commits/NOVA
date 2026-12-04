import { Controller, Get, Query, Req, UseGuards } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { WalletService } from './wallet.service';

type AuthenticatedRequest = { user: { sub: string } };

@Controller({ path: 'wallet', version: '1' })
@UseGuards(JwtAuthGuard)
export class WalletController {
  constructor(private readonly wallet: WalletService) {}

  @Get()
  getWallet(@Req() request: AuthenticatedRequest) {
    return this.wallet.getWallet(request.user.sub);
  }

  @Get('transactions')
  listTransactions(
    @Req() request: AuthenticatedRequest,
    @Query('limit') limit?: string,
  ) {
    return this.wallet.listTransactions(request.user.sub, limit);
  }
}
