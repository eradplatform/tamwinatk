# Muafa Store Functional Audit (`gmsnow/muafa-store`)

- **Repository**: `https://github.com/gmsnow/muafa-store`
- **Audited Commit**: `327bc5f908ae15d9693d57b8631d10da7104c830`
- **Source Tech Stack**: Next.js 16.3.2 (App Router + Server Actions + `/api/mobile/*` Route Handlers), React 19, Prisma 7.9.1 (`@prisma/adapter-pg`), PostgreSQL 16, `decimal.js`, `jose`, `bcryptjs`, Zod 4, Recharts, TanStack Table.
- **Classification Legend**:
  - **Implemented & Verified**: Production code exists and is exercised by `scripts/smoke*.ts` via `scripts/test-all.ts`.
  - **Implemented (Unverified)**: Production code exists in `src/`, no automated test/smoke script covers it.
  - **Partially Implemented**: Schema or partial service exists, but UI, multi-unit conversion, or workflow completeness is missing.
  - **Documented Only / Missing**: Claimed in `PROJECT_MAP.md` or required by Universal Grocery ERP, but removed or absent in actual code/schema.

---

## 1. Authentication, Sessions & Security
- **Feature Name**: Authentication, Lockout, Password Reset & RBAC
- **Existing Implementation**:
  - `src/features/auth/{actions,schema,service,session}.ts`, `src/features/auth/ui/{login-form,forgot-form,reset-form,change-password-form}.tsx`
  - `src/app/(auth)/{login,forgot-password,reset-password,change-password}/page.tsx`, `src/proxy.ts` (Next 16 middleware)
  - `src/shared/auth/rbac.ts` (`PERMISSIONS`, `ROLE_MATRIX`), `src/features/users/**`, `src/features/roles/**`, `src/app/api/mobile/auth/{login,logout,me}/route.ts`
- **Business Rules**:
  - Bcrypt cost factor `12` (`BCRYPT_ROUNDS = 12`).
  - IP-based failure throttling: `20` failed logins within `10` minutes (`IP_WINDOW_MINUTES = 10`, `IP_MAX_FAILURES = 20`) throws `TOO_MANY_ATTEMPTS`.
  - Account lockout driven by `SystemSettings.maxLoginAttempts` (default 5) and `lockoutMinutes` (default 15).
  - Account `status`: `ACTIVE`, `SUSPENDED`, `LOCKED`; uniform error message on unknown identity vs wrong password (prevents enumeration).
  - `mustChangePassword` flag enforced in `src/app/(app)/layout.tsx` redirecting to `/change-password`.
  - Single-use SHA-256 `PasswordResetToken` (1-hour expiry) revokes all active `Session` rows upon reset.
  - 6 seeded roles (`SUPER_ADMIN` wildcard `*`, `ADMINISTRATOR`, `MANAGER`, `CASHIER`, `INVENTORY_MANAGER`, `ACCOUNTANT`) + custom roles.
- **Database Entities**: `User`, `Role`, `Permission`, `RolePermission`, `Session`, `LoginActivity`, `PasswordResetToken`, `AuditLog`.
- **API / Service Behavior**: Server Actions + `jose` JWT inside `httpOnly` cookie for web; `/api/mobile/auth/*` bearer session routes for mobile.
- **Validation Rules**: Zod schemas (`loginSchema`, `forgotPasswordSchema`, `resetPasswordSchema`, `changeOwnPasswordSchema`), `SystemSettings.passwordMinLength` enforcement (`WEAK_PASSWORD`), self-deletion/self-suspension blocked, last active `SUPER_ADMIN` protected.
- **Permissions**: `users.view`, `users.manage`, `roles.manage`, `audit.view`.
- **UI Workflow**: Login -> forced `/change-password` if `mustChangePassword` -> `/dashboard`; `/users` and `/roles` management pages.
- **Tests**: `scripts/smoke-auth.ts` (16 checks) + `scripts/smoke-m10.ts` (users/roles checks). **Implemented & Verified** (note: `BUSINESS_OWNER` and `WAREHOUSE_MANAGER` roles are not in Muafa seed and must be added in target ERP; no `tenantId` or branch-scoped RBAC exists in Muafa).
- **Target Implementation Status**: **Partial** in Universal Grocery ERP (JWT + PIN + `PermissionsGuard` exist; lockout, IP throttle, `LoginActivity`, `mustChangePassword`, password reset, `BUSINESS_OWNER`/`WAREHOUSE_MANAGER`, and tenant/branch scoping to be added in Phase 1).

---

## 2. Products, Categories, Brands & Units
- **Feature Name**: Catalog Management, Multi-Barcode & Unit Conversions
- **Existing Implementation**:
  - `src/features/inventory/{actions,schema,service}.ts`, `src/features/inventory/ui/{product-form,product-edit-dialog,product-import-dialog,catalog-forms,export-csv-button}.tsx`
  - `src/app/(app)/inventory/{products,categories}/page.tsx`, `src/app/api/mobile/{products,categories}/route.ts`
- **Business Rules**:
  - Auto-generated `SKU-0001` sequence if omitted; duplicate SKU/barcode rejected (`DUPLICATE`).
  - `sellingPrice` must be `>= costPrice` on creation.
  - Every new product initializes an `Inventory` row (default qty `0` or `initialQty`), plus an initial `ProductBatch` if `expiryDate` is set.
  - Soft delete (`deletedAt`) blocked (`IN_USE`) if any `SaleItem` exists.
  - Nested `Category` enforces acyclic parent chain (`ensureNoCycle`) and blocks deletion if products or child categories exist.
  - CSV bulk import (`importProductsCsv`) validates required columns and returns row-by-row `ImportReport`.
  - **Gap Discovered**: `Unit` and `UnitConversion` (`fromUnitId`, `toUnitId`, `factor` `Decimal(18,6)`) exist in `schema.prisma` and `inventory/service.ts` (`lines 463–502`), **but there is NO dedicated `/inventory/units` or `/inventory/brands` UI page** in `src/app/(app)/inventory/`, and `createSale` / `receivePurchase` do **not** apply `UnitConversion` factors at transaction time!
- **Database Entities**: `Category`, `Brand`, `Unit`, `UnitConversion`, `Product`, `ProductBarcode`, `ProductBatch`, `Inventory`.
- **Tests**: Covered indirectly by `scripts/smoke.ts` and `scripts/smoke-procurement.ts`; CSV import/export and `UnitConversion` math have no dedicated unit/smoke tests (**Partially Implemented / Unverified for UnitConversions & Brands UI**).
- **Target Implementation Status**: **Partial** (`Product`, `Category`, `Unit`, `ProductUnitConversion`, `Barcode` exist in target Prisma schema; `Brand`, nested category cycle guard, multi-unit transaction conversion math, and CSV import/export to be added in Phase 2).

---

## 3. Inventory, Batches, FEFO & Stock Adjustments
- **Feature Name**: Event-Sourced Inventory, FEFO Batches & Stocktaking
- **Existing Implementation**:
  - `src/features/inventory/service.ts` (`listStock`, `listLowStock`, `listExpiringBatches`, `listMovements`, `createAdjustment`)
  - `src/app/(app)/inventory/{stock,expiring}/page.tsx`, `src/app/api/mobile/stock/route.ts`
- **Business Rules**:
  - Every stock delta creates an `InventoryMovement` inside a `Serializable` Prisma transaction; direct `Inventory.quantity` writes outside movements are forbidden.
  - `createAdjustment` creates `StockAdjustment` (`ADJ-000001`), `InventoryMovement`, and updates `Inventory`. Negative resulting stock throws `INSUFFICIENT_STOCK`.
  - Batch-tracked `DECREASE` or `SALE` consumes batches in **FEFO** order (`ORDER BY expiryDate ASC, createdAt ASC`).
  - **Gap Discovered**: `MovementType` defines `TRANSFER_IN`, `TRANSFER_OUT`, `DAMAGE`, `EXPIRED`, `OPENING`, **but Muafa is single-warehouse only (`Inventory.productId @unique`) — there are NO `Warehouse`, `StockTransfer`, or `Stocktake` models or workflows.**
- **Database Entities**: `Inventory`, `InventoryMovement`, `StockAdjustment`, `ProductBatch`.
- **Permissions**: `inventory.view`, `inventory.movements`, `inventory.adjust`, `inventory.batches`.
- **Tests**: `scripts/smoke.ts` verifies `createAdjustment` + FEFO + movement creation (**Implemented & Verified** for single-store stock & adjustments; **Missing** for multi-warehouse transfers & stocktaking).
- **Target Implementation Status**: **Partial** (target ERP already has multi-warehouse `StockBalance`, `StockMovement`, `Batch`; needs FEFO consumption logic, `StockAdjustment`, `StockTransfer`, and `Stocktake` in Phase 2).

---

## 4. Point of Sale (POS) & Sales
- **Feature Name**: POS Checkout, Split Payments, Cancellation & Thermal Receipt
- **Existing Implementation**:
  - `src/features/sales/{actions,schema,service}.ts`, `src/features/sales/ui/{pos-terminal,cancel-sale-button}.tsx`
  - `src/app/(app)/sales/{pos,orders,receipt/[id]}/page.tsx`, `src/app/api/mobile/{pos/checkout,sales}/route.ts`
- **Business Rules**:
  - `createSale` runs inside a `Serializable` transaction:
    1. Idempotent replay check via `clientId @unique`.
    2. Server-side price truth: re-fetches `Product.sellingPrice` and `Product.costPrice` from DB (never trusts client price).
    3. Merges duplicate product lines and checks `Inventory.quantity >= needed`.
    4. Computes `lineTotal`, `subtotal`, `itemDiscountTotal`, `invoiceDiscount`, `total`, `costTotal` via `decimal.js` (`HALF_UP`).
    5. Split payments (`CASH`, `CARD`, `BANK_TRANSFER`, `WALLET`, `CREDIT`): overpayment produces `changeDue`; shortfall becomes `creditAmount` (requires `customerId`, checks `!balanceFrozen`, validates `balance + creditAmount <= creditLimit`).
    6. FEFO batch deduction + `InventoryMovement` (`SALE`, negative qty, `costPrice` snapshot) + `Inventory.quantity` decrement.
    7. Customer `balance`, `totalPurchases`, `lastPurchaseAt`, and `CustomerTransaction` (`DEBT`) update.
  - `cancelSale` reverses aggregate stock + customer balance + status = `CANCELLED` (blocked if returns exist).
  - **Gaps Discovered**: Muafa has **NO Held/Parked Sales**, **NO Cash Register / Cashier Shift open-close**, and **NO multi-unit conversion** inside POS checkout.
- **Tests**: `scripts/smoke.ts` (22/22 checks) (**Implemented & Verified**).
- **Target Implementation Status**: **Partial** (target ERP already has `CashRegister`, `CashShift`, `isHeld`, and `idempotencyKey`; needs server-side price truth, `costPrice` snapshot, FEFO deduction, `clientId` idempotency, and `cancelSale` in Phase 3).

---

## 5. Sales Returns
- **Feature Name**: Atomic Sales Return & Refund Workflow
- **Existing Implementation**:
  - `createSaleReturn` in `src/features/sales/service.ts` (`lines 473–645`), `src/features/sales/ui/return-wizard.tsx`
- **Business Rules**:
  - Blocks returning `CANCELLED` invoices.
  - Per-line cap: `maxReturnable = sold - sum(priorReturns.quantity)` across all previous returns.
  - Restocks to original `batchId` from the `SALE` movement if `restock == true` (or creates synthetic `RET-*` batch), records `SALE_RETURN` `InventoryMovement`, and updates `Sale.status` (`PARTIALLY_REFUNDED` -> `REFUNDED`).
  - `CREDIT` refund decrements `Customer.balance` and appends a `REFUND` `CustomerTransaction`.
- **Permissions**: `sales.refund`.
- **Tests**: `scripts/smoke.ts` verifies partial return, restock, and over-return rejection (**Implemented & Verified**).
- **Target Implementation Status**: **Partial** (`SalesController.returnSale` exists in target ERP; needs per-line `maxReturnable` cap validation, `restock` toggle, original batch restoration, and `CustomerTransaction` ledger entry in Phase 3).

---

## 6. Procurement (Suppliers, Purchase Orders, Receiving & Returns)
- **Feature Name**: End-to-End Purchasing Lifecycle
- **Existing Implementation**:
  - `src/features/procurement/{actions,schema,service}.ts`, `src/features/procurement/ui/*`
  - `src/app/(app)/procurement/{suppliers,purchase-orders,receiving,purchases,returns}/page.tsx`, `src/app/api/mobile/{purchase-orders,receiving,suppliers}/route.ts`
- **Business Rules**:
  - Numbering: `PO-%06d`, `PUR-%06d`, `PRE-%06d`.
  - PO State Machine: `DRAFT -> PENDING -> APPROVED -> ORDERED -> PARTIALLY_RECEIVED -> RECEIVED`, `CANCELLED` allowed prior to receiving.
  - `receivePurchase`: validates same supplier & active PO status, enforces `line.quantity <= (ordered - receivedQty)` (`OVER_RECEIPT`), creates `Purchase` + `PurchaseItem` + `ProductBatch` (with `mfgDate`/`expDate`), appends `PURCHASE` `InventoryMovement`, increments `Inventory` and `Supplier.balance` (`+= due`), rolls up PO status.
  - `payPurchase`: decrements `Purchase.dueAmount` and `Supplier.balance`; blocks `amount > dueAmount`.
  - `createPurchaseReturn`: caps return per product (`purchased - alreadyReturned`, `OVER_RETURN`), consumes batches FEFO, creates `PURCHASE_RETURN` movements, decrements `Inventory` and `Supplier.balance` (when `CREDIT`).
- **Tests**: `scripts/smoke-procurement.ts` (24 checks) (**Implemented & Verified**).
- **Target Implementation Status**: **Partial** (target ERP has `Supplier`, `PurchaseInvoice`, `SupplierPayment`, `returnPurchase`; needs `PurchaseOrder` state machine, partial receiving + `OVER_RECEIPT` guard, `mfgDate`, and `OVER_RETURN` cap in Phase 4).

---

## 7. Customers, Credit Ledger & Loyalty
- **Feature Name**: Customer Accounts, Balance Freeze, Ledger & Loyalty
- **Existing Implementation**:
  - `src/features/customers/{actions,schema,service,dedupe,ledger}.ts`, `src/app/(app)/customers/**`, `src/app/api/mobile/{customers,customer-transactions}/route.ts`
- **Business Rules**:
  - Auto-codes `CUS-0001`. Soft delete blocked if `balance > 0`.
  - `balanceFrozen` blocks new debt (`BALANCE_FROZEN`) while allowing `PAYMENT`.
  - `recordCustomerTxn`: checks `DeletedKey` tombstone (`DELETED_KEY`), checks `clientId` idempotency, applies 6-hour identical-record duplicate defense, enforces `creditLimit` on `DEBT`, prevents `PAYMENT > balance`, records `balanceAfter` chain, and supports optional `imagePath` attachment.
  - **CRITICAL FINDING — Loyalty Points Removed in Muafa Store**: Although `PROJECT_MAP.md` (M7) documents loyalty points, migration `20260912000000_remove_loyalty_points/migration.sql` **dropped `loyalty_transactions`, `customers.loyaltyPoints`, `sales.loyaltyPointsEarned/Redeemed`, and loyalty `SystemSettings` columns**. Zero loyalty code remains in `src/features/customers/service.ts`.
- **Tests**: `scripts/smoke-customers.ts` (19 checks) (**Implemented & Verified** for credit/ledger/freeze/tombstone; **Missing / Removed** for loyalty).
- **Target Implementation Status**: **Partial** (target ERP has `Customer` with `loyaltyPoints`; needs `CustomerGroup`, `CustomerTransaction` with `balanceAfter`, `balanceFrozen`, `DeletedKey` tombstone, and full `LoyaltyTransaction` earn/redeem/adjust engine in Phase 5).

---

## 8. Expenses & Financial Management
- **Feature Name**: Operational Expenses & Financial Accounting
- **Existing Implementation**:
  - `src/features/expenses/{actions,schema,service}.ts`, `src/app/(app)/expenses/page.tsx`, `src/app/api/mobile/expenses/route.ts`
- **Business Rules**:
  - `EXP-%06d` numbering, linked to `ExpenseCategory`.
  - Deletion permitted only within 24 hours of `createdAt` (computed server-side).
  - **Gap Discovered**: Muafa Store has **NO Chart of Accounts, NO Journal Entries, NO Trial Balance, and NO Balance Sheet** — only `Expense` rows + SQL profit summary.
- **Tests**: `scripts/smoke-m9.ts` covers expense creation & 24h delete rule (**Implemented & Verified** for expenses; **Missing** for double-entry accounting).
- **Target Implementation Status**: **Done for Core Ledger, Partial for Statements** (target ERP already has `Account`, `JournalEntry`, `JournalEntryLine`, `ExpenseIncome`, and `Trial Balance`; needs `ExpenseCategory`, 24h delete rule, auto-posting journals from POS/Purchases/Expenses, P&L, Balance Sheet, and Cash Flow in Phase 6).

---

## 9. Reports & Analytics
- **Feature Name**: 8 Report Families + Financial Summary
- **Existing Implementation**:
  - `src/features/reports/{actions,schema,service}.ts`, `src/features/dashboard/service.ts`, `src/app/(app)/reports/{sales,purchases,profit,inventory,customers,suppliers,tax,expenses,summary}/page.tsx`, `src/app/api/mobile/reports/[type]/route.ts`
- **Business Rules**:
  - Authoritative SQL aggregations using `decimal.js`: Sales, Purchases, Profit (COGS snapshot), Inventory Valuation, Customers, Suppliers, Tax (Output/Input VAT), Expenses, plus `/reports/summary`.
  - Supports Excel (`exceljs`), CSV, and print.
- **Tests**: `scripts/smoke-reports.ts` (28 checks cross-checked against raw SQL) (**Implemented & Verified**).
- **Target Implementation Status**: **Partial** (target ERP has `/dashboard/analytics` + `/reports/sales` & `inventory` CSV; needs all 8+ report families, PDF/Excel exports, and slow-moving/debt reports in Phase 6).

---

## 10. Notifications, Global Search, Voice AI & Settings/Backups
- **Feature Name**: Condition-Scanned Notifications, Global Search, Settings & Backups
- **Existing Implementation**:
  - `src/features/notifications/service.ts`, `src/features/search/service.ts`, `src/features/settings/**`, `src/features/backups/service.ts`, `src/features/audit/service.ts`, `src/app/api/ai/transcribe/route.ts`
- **Business Rules**:
  - Notifications scan `LOW_STOCK`, `OUT_OF_STOCK`, `EXPIRING`, `EXPIRED`, `PENDING_PO`, `CREDIT_LIMIT`, deduped on `(type, entityId)` for unread rows with 20s TTL cache.
  - Global search (`min length 2`) queries top 5 matches across Products, Customers, Suppliers, Invoices (`Ctrl+K`).
  - Backups invoke `pg_dump` server-side, track `BackupRecord` (`IN_PROGRESS -> COMPLETED | FAILED`), and stream downloads without exposing DB credentials.
  - Optional Arabic Voice AI (`/api/ai/transcribe`) uses Cloudflare Whisper + Llama vocabulary correction (external AI dependency; optional enhancement).
- **Tests**: `scripts/smoke-m9.ts` (16 checks) + `scripts/smoke-m10.ts` (30 checks) (**Implemented & Verified**).
- **Target Implementation Status**: **Partial** (target ERP has `Notification`, `AuditLog`, `SystemSetting`, `BackupService`; needs condition-scanner dedupe, global search across all 6 entities, typed Store/Sales/Inventory/Localization/Security settings, and real `pg_dump` backup streaming in Phase 7).

---

## 11. Offline Sync & Multi-Tenancy
- **Feature Name**: Offline Outbox & Multi-Tenant Architecture
- **Existing Implementation**:
  - `src/shared/offline/outbox.ts` (browser IndexedDB queue for `SALE` and `CUSTOMER_TXN` + `DeletedKey` tombstone).
  - **Missing in Muafa Store**: Multi-tenant (`Tenant`, `Company`, `Branch`, `Warehouse`, RLS), Hybrid local branch server sync, and SQLite native offline DB.
- **Target Implementation Status**: Target ERP already has `Company`, `Branch`, `Warehouse`, `Device`, `SyncLog`, `IdempotencyKey`, and Drift SQLite/IndexedDB; Phase 1 & Phase 8–9 extend this to full `Tenant -> Company -> Branch -> Warehouse` + PostgreSQL RLS + Hybrid local/cloud sync.
