import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { APP_GUARD } from '@nestjs/core';
import { EradEntitlementGuard } from './auth/guards/erad-entitlement.guard';
import { AccountingModule } from './accounting/accounting.module';
import { AdminModule } from './admin/admin.module';
import { AuthModule } from './auth/auth.module';
import { CashRegisterModule } from './cash-register/cash-register.module';
import { CustomersModule } from './customers/customers.module';
import { DashboardModule } from './dashboard/dashboard.module';
import { InventoryModule } from './inventory/inventory.module';
import { OrganizationModule } from './organization/organization.module';
import { PrismaModule } from './prisma/prisma.module';
import { ProductsModule } from './products/products.module';
import { PurchasingModule } from './purchasing/purchasing.module';
import { ReportsModule } from './reports/reports.module';
import { SalesModule } from './sales/sales.module';
import { SuppliersModule } from './suppliers/suppliers.module';
import { SyncModule } from './sync/sync.module';
import { TenantsModule } from './tenants/tenants.module';

/**
 * Root NestJS module composing configuration, database access, authentication,
 * and all 24 Grocery ERP business domain modules.
 */
@Module({
  imports: [
    // Load .env variables globally across all modules
    ConfigModule.forRoot({ isGlobal: true }),
    // Global PostgreSQL / Prisma database service
    PrismaModule,
    // Multi-tenancy provisioning, subscription plans, and quota governance
    TenantsModule,
    // Multi-company, branch, and warehouse hierarchy
    OrganizationModule,
    // JWT & PIN authentication + RBAC guards
    AuthModule,
    // Catalog: products, categories, units, and barcodes
    ProductsModule,
    // Warehouse stock balances, immutable movements, and batch expiry
    InventoryModule,
    // Cash registers and cashier shift open/close reconciliation
    CashRegisterModule,
    // Customer directory, credit limits, and account ledgers
    CustomersModule,
    // POS checkout, split payments, held carts, and sales returns
    SalesModule,
    // Supplier directory and supplier payment tracking
    SuppliersModule,
    // Purchase invoices, batch receipts, and purchase returns
    PurchasingModule,
    // Chart of accounts, double-entry journal postings, trial balance, expenses/income
    AccountingModule,
    // Offline device registration, idempotent outbox push, and delta pull
    SyncModule,
    // KPI summary dashboard, BI analytics, and CSV exports
    DashboardModule,
    // Eight operational and financial reports plus CSV export
    ReportsModule,
    // Promotions, employees/attendance, roles/permissions, notifications, audit logs, settings, health & backups
    AdminModule,
  ],
  providers: [
    {
      provide: APP_GUARD,
      useClass: EradEntitlementGuard,
    },
  ],
})
export class AppModule {}
