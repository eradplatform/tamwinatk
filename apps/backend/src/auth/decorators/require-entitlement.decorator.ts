import { SetMetadata } from '@nestjs/common';

export const ENTITLEMENTS_KEY = 'entitlements';

/**
 * Marks a controller or route handler as requiring one or more SubscriptionPlan feature flags.
 */
export const RequireEntitlement = (...entitlements: string[]) =>
  SetMetadata(ENTITLEMENTS_KEY, entitlements);
