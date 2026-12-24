import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsOptional, IsString, IsUUID, MinLength } from 'class-validator';

/**
 * Request DTO for standard username and password authentication.
 */
export class LoginDto {
  // Unique login username (required non-empty string)
  @ApiProperty({ example: 'admin' })
  @IsString()
  @IsNotEmpty()
  username: string;

  // User plaintext password (minimum 4 characters)
  @ApiProperty({ example: 'admin' })
  @IsString()
  @MinLength(4)
  password: string;

  // Extend refresh session TTL when enabled (30 days vs 7 days)
  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @IsBoolean()
  rememberMe?: boolean;
}

/**
 * Request DTO for quick POS cashier PIN switching.
 */
export class PinLoginDto {
  // Cashier username (required non-empty string)
  @ApiProperty({ example: 'admin' })
  @IsString()
  @IsNotEmpty()
  username: string;

  // Numeric POS PIN (minimum 4 characters)
  @ApiProperty({ example: '1234' })
  @IsString()
  @MinLength(4)
  pin: string;
}

/**
 * Request DTO for rotating a refresh session token.
 */
export class RefreshTokenDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  refreshToken: string;
}

/**
 * Request DTO for switching active branch/company context within a tenant.
 */
export class SwitchContextDto {
  @ApiProperty()
  @IsUUID()
  branchId: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsUUID()
  companyId?: string;
}

/**
 * Request DTO for changing an authenticated user's own password.
 */
export class ChangePasswordDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  currentPassword: string;

  @ApiProperty()
  @IsString()
  @MinLength(8)
  newPassword: string;
}

/**
 * Request DTO for initiating password reset via username or email.
 */
export class ForgotPasswordDto {
  @ApiProperty({ example: 'admin@groceryerp.local' })
  @IsString()
  @IsNotEmpty()
  identity: string;
}

/**
 * Request DTO for signing in with a Google account ID token.
 */
export class GoogleLoginDto {
  // Google ID token returned by the Google Sign-In client
  @ApiProperty({ description: 'Google ID token (JWT) from the sign-in client' })
  @IsString()
  @IsNotEmpty()
  idToken: string;

  // Extend refresh session TTL when enabled (30 days vs 7 days)
  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @IsBoolean()
  rememberMe?: boolean;
}

/**
 * Request DTO for creating a new store account from a Google identity.
 */
export class GoogleRegisterDto {
  // Google ID token returned by the Google Sign-In client
  @ApiProperty({ description: 'Google ID token (JWT) from the sign-in client' })
  @IsString()
  @IsNotEmpty()
  idToken: string;

  // Optional store name; defaults to "<Google name> Store"
  @ApiPropertyOptional({ example: 'Fresh Mart' })
  @IsOptional()
  @IsString()
  storeName?: string;
}

/**
 * Request DTO for consuming a single-use password reset token.
 */
export class ResetPasswordDto {
  @ApiProperty()
  @IsString()
  @IsNotEmpty()
  token: string;

  @ApiProperty()
  @IsString()
  @MinLength(8)
  newPassword: string;
}

/**
 * Request DTO for exchanging a short-lived ERAD Ed25519/EdDSA gateway assertion
 * for a Grocery NestJS JWT session.
 */
export class EradExchangeDto {
  @ApiProperty({ description: 'Short-lived ERAD EdDSA JWS gateway assertion' })
  @IsString()
  @IsNotEmpty()
  assertion: string;

  @ApiPropertyOptional({ example: 'My Grocery Store' })
  @IsOptional()
  @IsString()
  storeName?: string;

  @ApiPropertyOptional({ example: false })
  @IsOptional()
  @IsBoolean()
  rememberMe?: boolean;
}
