# Multi-Tenancy & Authorization Architecture — Universal Grocery ERP

## 1. Hierarchy & Isolation Model

Every operational record belongs to a strict 4-level organizational hierarchy:

```
Tenant (Account / Subscriber)
  └── Company (Legal Entity / Tax ID / Base Currency)
        └── Branch (Retail Store / Supermarket Location)
              └── Warehouse (Sellable Floor, Backroom, Cold Storage, Damaged)
```

### Tenant Operating Modes
A `Tenant` configures its deployment mode in `Tenant.operatingMode`:
- **`CLOUD`**: All branches connect directly to the central cloud NestJS + PostgreSQL cluster (with client-side Drift offline POS resilience).
- **`LOCAL`**: Single self-hosted branch server running PostgreSQL locally with zero external dependency.
- **`HYBRID`**: Each branch runs an on-premise NestJS + PostgreSQL node synchronized bidirectionally with the Cloud Hub for consolidated reporting and inter-branch stock transfers.

---

## 2. Database Isolation: PostgreSQL Row-Level Security (RLS)

Application-layer `WHERE tenantId = ...` checks are reinforced by mandatory **PostgreSQL RLS** so a bug or missed filter can never leak data between tenants.

### Request-Scoped Transaction Context
For every authenticated HTTP request or background sync job, the NestJS `TenantContextInterceptor` / Prisma middleware opens the database unit of work with:
```sql
SELECT set_config('app.current_tenant_id', $1, true);
SELECT set_config('app.current_branch_id', $2, true);
```
Because the third argument is `true` (`is_local`), the setting applies strictly to the current transaction and automatically clears on connection return to the pool.

### Standard RLS Policy Template
Applied to every tenant-owned table (`Product`, `StockBalance`, `StockMovement`, `SalesInvoice`, `Customer`, `PurchaseOrder`, `Account`, `JournalEntry`, etc.):
```sql
ALTER TABLE "SalesInvoice" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "SalesInvoice" FORCE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation_sales_invoice ON "SalesInvoice"
  USING ("tenantId" = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId" = current_setting('app.current_tenant_id', true));
```
Platform-level `SUPER_ADMIN` maintenance jobs that inspect cross-tenant metrics execute only via an explicit platform-admin database role (`BYPASSRLS`) on dedicated `/api/v1/platform/*` endpoints.

---

## 3. Authentication & JWT Context

### JWT Access Payload
```json
{
  "sub": "usr_01J...",
  "tenantId": "ten_01J...",
  "companyId": "cmp_01J...",
  "branchId": "brn_01J...",
  "roleCode": "MANAGER",
  "sessionId": "ses_01J...",
  "iat": 1765000000,
  "exp": 1765003600
}
```

### Context Validation Guard (`TenantBranchGuard`)
1. Verify `Session` is active (`revokedAt IS NULL` and `expiresAt > NOW()`).
2. Verify `Tenant.status === 'ACTIVE'` or `'TRIAL'` (within `trialEndsAt`).
3. Verify `TenantMembership` grants access to `(tenantId, companyId, branchId)` (or `branchId IS NULL` for tenant/company-wide roles).
4. If the client sends `X-Branch-Id` differing from the token's default branch, validate `TenantMembership` before switching execution scope.
5. Reject deactivated or locked users (`AccountStatus.SUSPENDED` / `LOCKED`) immediately even if a previously issued JWT has not expired.

---

## 4. Granular RBAC & Branch-Scoped Permissions

### Baseline System Roles (Seeded per Tenant, Read-Only System Flag)
| Role | Intended Scope | Core Capabilities |
| :--- | :--- | :--- |
| **`SUPER_ADMIN`** | Platform / Tenant Owner | Wildcard `*` across tenant + system/backup management |
| **`BUSINESS_OWNER`** | Multi-Company / Multi-Branch | Full executive access across all companies, branches, financial reports, plans, and approvals |
| **`ADMINISTRATOR`** | Tenant Admin | Users, roles, branches, warehouses, settings, audit logs, and full operational modules |
| **`MANAGER`** | Branch / Store Manager | Branch POS, sales cancellations/returns, purchasing, inventory adjustments, transfers, stocktakes, shifts, customer credit approvals, branch analytics |
| **`CASHIER`** | POS Terminal | Open/close own cash shift, create/hold/resume sales, scan barcodes, process limited returns (if granted), record customer payments |
| **`INVENTORY_MANAGER`** | Catalog & Stock Control | Products, categories, brands, unit conversions, batches/expiry, adjustments, transfers, stocktakes |
| **`WAREHOUSE_MANAGER`** | Warehouse Logistics | Purchase receiving, PO inspection, batch putaway, stock transfers dispatch/receipt, stocktaking |
| **`ACCOUNTANT`** | Finance & GL | Chart of Accounts, manual journal entries, expenses, supplier/customer ledger reconciliation, Trial Balance, P&L, Balance Sheet, tax reports, period closing |

### Custom Roles
Tenants can create custom roles (e.g., `SENIOR_CASHIER`, `RECEIVING_CLERK`) by toggling granular permissions from the permission catalog (`dashboard.view`, `pos.sell`, `pos.discount_override`, `sales.cancel`, `sales.return`, `products.manage`, `inventory.adjust`, `inventory.transfer`, `inventory.stocktake`, `purchases.receive`, `purchases.return`, `customers.credit_override`, `accounting.journal`, `accounting.close`, `reports.financial`, `users.manage`, `roles.manage`, `backups.manage`, `sync.manage`).

---

## 5. Subscription Plans & Entitlement Enforcement

Enforced both in NestJS (`@RequireEntitlement('hybridSync')` guard) and hidden/badged cleanly in the Flutter navigation shell:

| Capability / Quota | `STARTER` | `GROWTH` | `ENTERPRISE` |
| :--- | :---: | :---: | :---: |
| Max Companies | 1 | 1 | Unlimited |
| Max Branches | 1 | 5 | Unlimited |
| Max Warehouses | 2 | 15 | Unlimited |
| Max Users / POS Devices | 5 users / 2 POS | 25 users / 10 POS | Unlimited |
| Core POS, Inventory, Procurement, Customers | Yes | Yes | Yes |
| Multi-Unit Conversions & Expiry Alerts | Yes | Yes | Yes |
| Multi-Branch Stock Transfers & Stocktaking | No | Yes | Yes |
| Double-Entry GL, P&L, Balance Sheet & Period Close | Basic Expenses | Full GL | Full GL + Multi-Company |
| Loyalty Programs & Tiers | No | Yes | Yes |
| Hybrid Branch Local Server + Cloud Sync | No | Optional Add-on | Yes |
| Automated Offsite Backups & Custom Roles | No | Yes | Yes |

### Quota Checks
Creating a new `Branch`, `Warehouse`, `User`, or `Device` queries active count for `tenantId` inside a transaction against `SubscriptionPlan` limits and returns `403 PLAN_ENTITLEMENT_REQUIRED` with upgrade metadata when exceeded.
