import { Body, Controller, Post, UseGuards, Req, Get } from '@nestjs/common';
import { AuthService } from './auth.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';
import { VerifyCodeDto } from './dto/verify-code.dto';
import { RequestResetDto } from './dto/request-reset.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';
import { RefreshTokenDto } from './dto/refresh-token.dto';
import { JwtAuthGuard } from './guards/jwt-auth.guard';
import { RateLimit } from '../security/rate-limit.decorator';

@Controller({ path: 'auth', version: '1' })
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @RateLimit({ limit: 1200, windowSeconds: 60 })
  @Post('register')
  register(@Body() dto: RegisterDto) {
    return this.auth.register(dto);
  }

  @RateLimit({ limit: 10, windowSeconds: 900 })
  @Post('verify-email')
  verifyEmail(@Body() dto: VerifyCodeDto) {
    return this.auth.verifyEmail(dto);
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
  @Get('me')
  me(@Req() request: { user: { sub: string; roles: string[] } }) {
    return { userId: request.user.sub, roles: request.user.roles };
  }

  @RateLimit({ limit: 10, windowSeconds: 900 })
  @Post('login')
  login(@Body() dto: LoginDto) {
    return this.auth.login(dto);
  }
}