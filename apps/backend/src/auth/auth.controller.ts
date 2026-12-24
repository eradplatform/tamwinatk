import { Body, Controller, Get, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthService } from './auth.service';
import { EradExchangeService } from './erad-exchange.service';
import { RequirePermissions } from './decorators/require-permissions.decorator';
import { GoogleAuthService } from './google-auth.service';
import {
  ChangePasswordDto,
  EradExchangeDto,
  ForgotPasswordDto,
  GoogleLoginDto,
  GoogleRegisterDto,
  LoginDto,
  PinLoginDto,
  RefreshTokenDto,
  ResetPasswordDto,
  SwitchContextDto,
} from './dto/login.dto';
import { JwtAuthGuard } from './guards/jwt-auth.guard';
import { PermissionsGuard } from './guards/permissions.guard';

/**
 * HTTP controller handling authentication, session refresh/revocation,
 * branch context switching, password lifecycle, and login activity audit.
 */
@ApiTags('Auth')
@Controller('auth')
export class AuthController {
  constructor(
    private readonly authService: AuthService,
    private readonly googleAuthService: GoogleAuthService,
    private readonly eradExchangeService: EradExchangeService,
  ) {}

  private extractMeta(req: any) {
    const forwarded = req.headers?.['x-forwarded-for'];
    const ipAddress = Array.isArray(forwarded)
      ? forwarded[0]
      : typeof forwarded === 'string'
        ? forwarded.split(',')[0].trim()
        : req.ip || req.socket?.remoteAddress || 'unknown';
    const userAgent = req.headers?.['user-agent'];
    return { ipAddress, userAgent };
  }

  @Post('login')
  @ApiOperation({ summary: 'Authenticate with username and password' })
  login(@Body() dto: LoginDto, @Req() req: any) {
    return this.authService.login(dto, this.extractMeta(req));
  }

  @Post('google')
  @ApiOperation({ summary: 'Authenticate with a Google account ID token' })
  googleLogin(@Body() dto: GoogleLoginDto, @Req() req: any) {
    return this.googleAuthService.login(dto, this.extractMeta(req));
  }

  @Post('google/register')
  @ApiOperation({ summary: 'Create a new store account from a Google account ID token' })
  googleRegister(@Body() dto: GoogleRegisterDto, @Req() req: any) {
    return this.googleAuthService.register(dto, this.extractMeta(req));
  }

  @Post('erad-exchange')
  @ApiOperation({ summary: 'Exchange a short-lived ERAD Ed25519 assertion for a Grocery JWT session' })
  eradExchange(@Body() dto: EradExchangeDto, @Req() req: any) {
    return this.eradExchangeService.exchange(dto, this.extractMeta(req));
  }

  @Post('erad-sync-entitlements')
  @ApiOperation({ summary: 'Refresh ERAD subscription status and feature entitlements using a fresh gateway assertion' })
  eradSyncEntitlements(@Body() dto: EradExchangeDto) {
    return this.eradExchangeService.syncEntitlements(dto);
  }

  @Post('pin-login')
  @ApiOperation({ summary: 'Quick POS cashier switch using PIN' })
  pinLogin(@Body() dto: PinLoginDto, @Req() req: any) {
    return this.authService.pinLogin(dto, this.extractMeta(req));
  }

  @Post('refresh')
  @ApiOperation({ summary: 'Rotate session refresh token and issue fresh access token' })
  refresh(@Body() dto: RefreshTokenDto, @Req() req: any) {
    return this.authService.refresh(dto, this.extractMeta(req));
  }

  @Post('logout')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Revoke current session' })
  logout(@Req() req: any) {
    return this.authService.logout(req.user.userId, req.user.sessionId);
  }

  @Get('me')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Get live user profile, memberships, permissions, and entitlements' })
  me(@Req() req: any) {
    return this.authService.getMe(req.user);
  }

  @Post('switch-context')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Switch active branch/company context within tenant' })
  switchContext(@Req() req: any, @Body() dto: SwitchContextDto) {
    return this.authService.switchContext(req.user.userId, req.user.sessionId, dto, this.extractMeta(req));
  }

  @Post('change-password')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Change authenticated user password and clear mustChangePassword' })
  changePassword(@Req() req: any, @Body() dto: ChangePasswordDto) {
    return this.authService.changePassword(
      req.user.userId,
      req.user.sessionId,
      dto,
      this.extractMeta(req),
    );
  }

  @Post('forgot-password')
  @ApiOperation({ summary: 'Initiate password reset token via username or email' })
  forgotPassword(@Body() dto: ForgotPasswordDto) {
    return this.authService.forgotPassword(dto);
  }

  @Post('reset-password')
  @ApiOperation({ summary: 'Complete password reset using single-use token' })
  resetPassword(@Body() dto: ResetPasswordDto, @Req() req: any) {
    return this.authService.resetPassword(dto, this.extractMeta(req));
  }

  @Get('login-activity')
  @UseGuards(JwtAuthGuard, PermissionsGuard)
  @RequirePermissions('users.view')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'List tenant login attempts and IP throttling records' })
  loginActivity(@Req() req: any, @Query('limit') limit?: string) {
    return this.authService.listLoginActivity(req.user.tenantId, limit ? Number(limit) : 100);
  }
}
