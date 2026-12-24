import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { TenantsModule } from '../tenants/tenants.module';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { EradExchangeService } from './erad-exchange.service';
import { GoogleAuthService } from './google-auth.service';
import { EntitlementGuard } from './guards/entitlement.guard';
import { EradEntitlementGuard } from './guards/erad-entitlement.guard';
import { PermissionsGuard } from './guards/permissions.guard';
import { TenantBranchGuard } from './guards/tenant-branch.guard';
import { JwtStrategy } from './strategies/jwt.strategy';

/**
 * Authentication & Authorization module providing JWT + Session management,
 * PIN login, Passport validation, RBAC, tenant/branch scoping, and plan entitlements.
 */
@Module({
  imports: [
    PassportModule,
    TenantsModule,
    JwtModule.register({
      secret: process.env.JWT_SECRET || 'change_me_super_secret_jwt_key_min_32_chars',
      signOptions: { expiresIn: process.env.JWT_EXPIRES_IN || '15m' },
    }),
  ],
  controllers: [AuthController],
  providers: [
    AuthService,
    GoogleAuthService,
    EradExchangeService,
    JwtStrategy,
    PermissionsGuard,
    TenantBranchGuard,
    EntitlementGuard,
    EradEntitlementGuard,
  ],
  exports: [AuthService, JwtModule, PermissionsGuard, TenantBranchGuard, EntitlementGuard, EradEntitlementGuard],
})
export class AuthModule {}
