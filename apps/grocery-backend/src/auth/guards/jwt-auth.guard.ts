import { Injectable } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';

/**
 * Route guard enforcing Passport JWT bearer token authentication.
 */
@Injectable()
export class JwtAuthGuard extends AuthGuard('jwt') {}
