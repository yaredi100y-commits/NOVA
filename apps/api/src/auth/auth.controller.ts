import { Body, Controller, Post, UseGuards, Req, Get, Delete, Param } from '@nestjs/common';
import { AuthService } from './auth.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';
import { VerifyCodeDto } from './dto/verify-code.dto';
import { RequestResetDto } from './dto/request-reset.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';
import { ChangePasswordDto } from './dto/change-password.dto';
import { AccountDeletionPasswordDto } from './dto/account-deletion-password.dto';
import { RefreshTokenDto } from './dto/refresh-token.dto';
import { JwtAuthGuard } from './guards/jwt-auth.guard';
import { RateLimit } from '../security/rate-limit.decorator';

type AuthRequest = { user: { sub: string; roles: string[]; sid: string }; headers: { 'user-agent'?: string } };

@Controller({ path: 'auth', version: '1' })
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @RateLimit({ limit: 10, windowSeconds: 900 })
  @Post('register')
  register(@Body() dto: RegisterDto) {
    return this.auth.register(dto);
  }

  @RateLimit({ limit: 10, windowSeconds: 900 })
  @Post('verify-email')
  verifyEmail(@Body() dto: VerifyCodeDto, @Req() request: AuthRequest) {
    return this.auth.verifyEmail(dto, request.headers['user-agent']);
  }

  @RateLimit({ limit: 5, windowSeconds: 3600 })
  @Post('resend-verification')
  resendVerification(@Body() dto: RequestResetDto) {
    return this.auth.resendVerification(dto);
  }

  @RateLimit({ limit: 5, windowSeconds: 3600 })
  @Post('password/forgot')
  requestPasswordReset(@Body() dto: RequestResetDto) {
    return this.auth.requestPasswordReset(dto);
  }

  @RateLimit({ limit: 5, windowSeconds: 900 })
  @Post('password/reset')
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.auth.resetPassword(dto);
  }

  @RateLimit({ limit: 60, windowSeconds: 60 })
  @Post('refresh')
  refresh(@Body() dto: RefreshTokenDto) {
    return this.auth.refresh(dto.refreshToken);
  }

  @RateLimit({ limit: 60, windowSeconds: 60 })
  @Post('logout')
  logout(@Body() dto: RefreshTokenDto) {
    return this.auth.logout(dto.refreshToken);
  }

  @UseGuards(JwtAuthGuard)
  @Get('sessions')
  sessions(@Req() request: AuthRequest) {
    return this.auth.listSessions(request.user.sub, request.user.sid);
  }

  @UseGuards(JwtAuthGuard)
  @Delete('sessions/others')
  revokeOtherSessions(@Req() request: AuthRequest) {
    return this.auth.revokeOtherSessions(request.user.sub, request.user.sid);
  }

  @UseGuards(JwtAuthGuard)
  @Delete('sessions/:sessionId')
  revokeSession(@Req() request: AuthRequest, @Param('sessionId') sessionId: string) {
    return this.auth.revokeSession(request.user.sub, sessionId, request.user.sid);
  }

  @UseGuards(JwtAuthGuard)
  @Post('password/change')
  changePassword(@Req() request: AuthRequest, @Body() dto: ChangePasswordDto) {
    return this.auth.changePassword(request.user.sub, request.user.sid, dto);
  }

  @UseGuards(JwtAuthGuard)
  @RateLimit({ limit: 3, windowSeconds: 3600 })
  @Post('account-deletion/request')
  requestAccountDeletion(@Req() request: AuthRequest, @Body() dto: AccountDeletionPasswordDto) {
    return this.auth.requestAccountDeletion(request.user.sub, dto);
  }

  @UseGuards(JwtAuthGuard)
  @RateLimit({ limit: 5, windowSeconds: 3600 })
  @Post('account-deletion/cancel')
  cancelAccountDeletion(@Req() request: AuthRequest, @Body() dto: AccountDeletionPasswordDto) {
    return this.auth.cancelAccountDeletion(request.user.sub, dto);
  }

  @UseGuards(JwtAuthGuard)
  @Get('me')
  me(@Req() request: AuthRequest) {
    return { userId: request.user.sub, roles: request.user.roles };
  }

  @RateLimit({ limit: 10, windowSeconds: 900 })
  @Post('login')
  login(@Body() dto: LoginDto, @Req() request: AuthRequest) {
    return this.auth.login(dto, request.headers['user-agent']);
  }
}