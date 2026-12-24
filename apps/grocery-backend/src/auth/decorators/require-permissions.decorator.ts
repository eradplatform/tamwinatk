import { SetMetadata } from '@nestjs/common';

// Metadata key read by PermissionsGuard to inspect required route permissions
export const PERMISSIONS_KEY = 'permissions';

/**
 * Decorator attaching required RBAC permission codes to a controller class or route handler.
 */
export const RequirePermissions = (...permissions: string[]) =>
  // Store permission code array in NestJS reflection metadata
  SetMetadata(PERMISSIONS_KEY, permissions);
