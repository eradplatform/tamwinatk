import { Injectable, OnModuleDestroy, OnModuleInit } from '@nestjs/common';
import { Prisma, PrismaClient } from '@prisma/client';

/**
 * NestJS wrapper around PrismaClient managing PostgreSQL connection lifecycle hooks
 * and transaction-scoped multi-tenant PostgreSQL RLS context execution.
 */
@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  /**
   * Establishes the PostgreSQL connection pool when the Nest module initializes.
   */
  async onModuleInit() {
    // Open database connection pool
    await this.$connect();
  }

  /**
   * Gracefully closes all PostgreSQL connections when the application shuts down.
   */
  async onModuleDestroy() {
    // Drain and disconnect database pool
    await this.$disconnect();
  }

  /**
   * Executes a callback inside a PostgreSQL transaction bound to `grocery_erp_app`
   * with `app.current_tenant_id` (and optional `app.current_branch_id`) enforced via RLS.
   */
  async runInTenantContext<T>(
    tenantId: string,
    branchId: string | null,
    fn: (tx: Prisma.TransactionClient) => Promise<T>,
  ): Promise<T> {
    return this.$transaction(async (tx) => {
      await tx.$executeRawUnsafe(`SET LOCAL ROLE grocery_erp_app`);
      await tx.$executeRaw`SELECT set_config('app.current_tenant_id', ${tenantId}, true)`;
      await tx.$executeRaw`SELECT set_config('app.current_branch_id', ${branchId ?? ''}, true)`;
      return fn(tx);
    });
  }
}
