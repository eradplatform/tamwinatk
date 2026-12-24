import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { PERMISSIONS_KEY } from '../decorators/require-permissions.decorator';

/**
 * Authorization guard verifying that the authenticated user possesses all
 * permission codes declared via @RequirePermissions().
 */
@Injectable()
export class PermissionsGuard implements CanActivate {
  /**
   * Injects NestJS Reflector to read route/class permission metadata.
   */
  constructor(private readonly reflector: Reflector) {}

  /**
   * Evaluates whether the current HTTP request satisfies required permissions.
   */
  canActivate(context: ExecutionContext): boolean {
    // Read permissions metadata from handler first, then fallback to controller class
    const requiredPermissions = this.reflector.getAllAndOverride<string[]>(PERMISSIONS_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);

    // Allow access immediately if no specific permissions are required
    if (!requiredPermissions || requiredPermissions.length === 0) {
      return true;
    }

    // Extract authenticated user object attached by JwtAuthGuard
    const { user } = context.switchToHttp().getRequest();
    // Default to empty list if user or permissions claim is missing
    const userPermissions: string[] = user?.permissions || [];

    // Wildcard '*' grants unrestricted permission access (SuperAdmin)
    if (userPermissions.includes('*')) {
      return true;
    }

    // Ensure every required permission is present in user's granted permissions
    const hasAll = requiredPermissions.every((perm) => userPermissions.includes(perm));
    // Throw HTTP 403 Forbidden when any required permission is absent
    if (!hasAll) {
      throw new ForbiddenException('Insufficient permissions');
    }

    // Grant access to route handler
    return true;
  }
}
