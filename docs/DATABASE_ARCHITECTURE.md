# Database Architecture — Universal Grocery ERP

## 1. Overview & Engine Requirements

Universal Grocery ERP uses **PostgreSQL 18** as its authoritative relational database (both on the cloud server and on optional branch-local hybrid servers) accessed via **Prisma**, paired with **Drift (SQLite / IndexedDB)** on Flutter client devices for offline-first POS and mobile workflows.

### Core Storage Principles
1. **Exact Decimal Arithmetic**: All monetary fields use `DECIMAL(14,2)` (or `DECIMAL(14,4)` where 4dp unit cost/pricing is required) and all stock quantities/conversion factors use `DECIMAL(12,3)` or `DECIMAL(12,4)`. Floating-point `FLOAT`/`DOUBLE` types are strictly prohibited for quantities and money.
2. **Immutable Ledger Pattern**: Inventory levels (`StockBalance`) and customer balances (`Customer.balance` / `CustomerTransaction.balanceAfter`) are never edited directly in place without an accompanying immutable `StockMovement` or `CustomerTransaction` row inside the same ACID database transaction.
3. **Historical Snapshots**: Transactional lines (`SalesInvoiceItem`, `PurchaseInvoiceItem`, `PurchaseOrderItem`, `SaleReturnItem`, `PurchaseReturnItem`) snapshot unit names, conversion factors, unit prices, and `costPrice` at execution time so historical reports remain invariant when catalog prices change.
4. **Concurrency & Isolation**: Stock-mutating, cash-shift, and customer-credit operations execute inside `Serializable` (or explicit row-locked `SELECT ... FOR UPDATE`) Prisma transactions.
5. **Multi-Tenant Isolation**: Every tenant-owned table carries `tenantId` (plus `companyId` and `branchId` where organization- or branch-scoped) backed by PostgreSQL Row-Level Security (RLS) and compound indexes starting with `tenantId`.

---

## 2. Baseline Comparison: Existing ERP vs. Muafa Store vs. Target Schema

| Domain | Existing Universal ERP (`apps/backend/prisma/schema.prisma`) | Muafa Store (`prisma/schema.prisma`) | Target Phase 1+ Unified Schema |
| :--- | :--- | :--- | :--- |
| **Multi-Tenancy & Plans** | `Company`, `Branch`, `Warehouse` (single-company starter) | Single-store only (`StoreSettings`, `SystemSettings`) | Add `Tenant`, `TenantMembership`, `SubscriptionPlan`, `TenantSubscription`, `TenantInvoice`; link `Company`, `Branch`, `Warehouse`, and all domain tables to `tenantId` |
| **Auth, Sessions & Security** | `Role`, `Permission`, `RolePermission`, `User`, `EmployeeAttendance` | `User`, `Role`, `Permission`, `RolePermission`, `Session`, `LoginActivity`, `PasswordResetToken`, `AccountStatus` | Keep `User`, `Role`, `Permission`, `RolePermission`, `EmployeeAttendance`; add `Session`, `LoginActivity`, `PasswordResetToken`, `AccountStatus`, `failedLoginAttempts`, `lockedUntil`, `mustChangePassword`, branch/tenant-scoped role assignments |
| **Catalog & Units** | `Category`, `Unit`, `Product`, `ProductUnitConversion`, `Barcode` | `Category` (nested), `Brand`, `Unit`, `UnitConversion`, `Product`, `ProductBarcode` | Add `Brand`; enrich `Category` (parentId cycle guard, Arabic/English names), `Product` (`nameAr`, `nameEn`, `minStock`, `isBatchTracked`, `trackExpiry`, `expiryAlertDays`, `status`), `Unit` & `UnitConversion` (validated positive multipliers, base unit flag) |
| **Inventory & Warehousing** | `Batch`, `StockBalance`, `StockMovement` | `ProductBatch`, `Inventory`, `InventoryMovement`, `StockAdjustment` | Unify warehouse-aware `Batch` (`expiryDate`, `manufacturingDate`), `StockBalance` (`branchId`, `warehouseId`, `productId`, `batchId`), immutable `StockMovement` (enum `MovementType`), plus add `StockAdjustment`, `StockTransfer` (+ `StockTransferItem`), `Stocktake` (+ `StocktakeItem`) |
| **Procurement** | `Supplier`, `PurchaseInvoice`, `PurchaseInvoiceItem`, `SupplierPayment` | `Supplier`, `PurchaseOrder`, `PurchaseOrderItem`, `Purchase`, `PurchaseItem`, `PurchaseReturn`, `PurchaseReturnItem` | Retain `Supplier`, `PurchaseInvoice`, `PurchaseInvoiceItem`, `SupplierPayment`; add `PurchaseOrder` (7-state lifecycle) + `PurchaseOrderItem`, partial `receivedQuantity` tracking, and `PurchaseReturn` + `PurchaseReturnItem` |
| **POS, Cash & Sales** | `CashRegister`, `CashShift`, `SalesInvoice`, `SalesInvoiceItem`, `SalesPayment`, `Promotion` | `Sale`, `SaleItem`, `SalePayment`, `SaleReturn`, `SaleReturnItem`, `SaleStatus` | Retain `CashRegister`, `CashShift` (`OPEN`/`CLOSED`, variance), `Promotion`, `SalesInvoice` (`isHeld`, `clientId`), `SalesInvoiceItem` (`costPrice` snapshot, unit conversion factor), `SalesPayment`; add `SaleReturn` + `SaleReturnItem` (per-line return cap & original batch restock) |
| **Customers & Loyalty** | `Customer` | `CustomerGroup`, `Customer`, `CustomerTransaction`, `DeletedKey` *(loyalty removed in `20260912000000`)* | Add `CustomerGroup`, `CustomerTransaction` (`balanceAfter`, `type`), `DeletedKey` (tombstone), `balanceFrozen`, `creditLimit`, `imagePath`; add `LoyaltyProgram`, `LoyaltyTier`, `LoyaltyTransaction` for enterprise retail parity |
| **Accounting & Expenses** | `Account`, `JournalEntry`, `JournalEntryLine`, `ExpenseIncome` | `ExpenseCategory`, `Expense` (no double-entry GL) | Keep double-entry GL (`Account`, `JournalEntry`, `JournalEntryLine`) + `ExpenseCategory` + `Expense` + add `AccountingPeriod` (fiscal lock / close) |
| **System, Audit & Sync** | `Device`, `IdempotencyKey`, `SyncLog`, `AuditLog`, `Notification`, `SystemSetting` | `AuditLog`, `StoreSettings`, `SystemSettings`, `BackupRecord`, `Notification` | Retain all existing system models; add `BackupRecord`, `OutboxEvent`, `InboxEvent`, `SyncConflict`, and enrich `Notification` with `(type, entityId)` deduplication and `tenantId`/`branchId` scoping |

---

## 3. Target Table Catalog by Domain

### 3.1 Multi-Tenancy & Subscriptions
- **`Tenant`**: `id`, `slug` (unique), `name`, `status` (`TRIAL`, `ACTIVE`, `SUSPENDED`, `CANCELLED`), `operatingMode` (`CLOUD`, `LOCAL`, `HYBRID`), `defaultCurrency`, `defaultLocale`, `createdAt`, `updatedAt`.
- **`SubscriptionPlan`**: `id`, `code` (`STARTER`, `GROWTH`, `ENTERPRISE`), `name`, `maxBranches`, `maxWarehouses`, `maxUsers`, `maxPosDevices`, `featuresJson` (entitlement flags: `multiWarehouse`, `doubleEntryGl`, `hybridSync`, `loyalty`, `batchFefo`, `stocktaking`), `monthlyPrice`, `annualPrice`.
- **`TenantSubscription`**: `id`, `tenantId`, `planId`, `status`, `startsAt`, `endsAt`, `trialEndsAt`.
- **`TenantMembership`**: `id`, `tenantId`, `userId`, `companyId` (nullable), `branchId` (nullable), `roleId`, `isDefault`, `status`. Enables one user identity to belong to multiple tenants or hold distinct branch roles.

### 3.2 Organization
- **`Company`**: `id`, `tenantId`, `name`, `nameAr`, `taxNumber`, `commercialReg`, `currency`, `fiscalYearStartMonth`, `logoUrl`.
- **`Branch`**: `id`, `tenantId`, `companyId`, `code`, `name`, `nameAr`, `address`, `phone`, `timezone`, `isHeadquarters`, `isActive`.
- **`Warehouse`**: `id`, `tenantId`, `companyId`, `branchId`, `code`, `name`, `nameAr`, `type` (`SELLABLE`, `BACKROOM`, `COLD_STORAGE`, `DAMAGED`), `isDefault`, `isActive`.

### 3.3 Security, Identity & Workforce
- **`User`**: `id`, `tenantId`, `username`, `email`, `fullName`, `passwordHash` (`bcrypt` cost 12), `status` (`AccountStatus`: `ACTIVE`, `SUSPENDED`, `LOCKED`), `failedLoginAttempts`, `lockedUntil`, `mustChangePassword`, `lastLoginAt`.
- **`Role` / `Permission` / `RolePermission`**: Tenant-extensible RBAC supporting 8 system baseline roles (`SUPER_ADMIN`, `BUSINESS_OWNER`, `ADMINISTRATOR`, `MANAGER`, `CASHIER`, `INVENTORY_MANAGER`, `ACCOUNTANT`, `WAREHOUSE_MANAGER`) and custom tenant roles.
- **`Session`**: `id`, `tenantId`, `userId`, `refreshTokenHash`, `deviceId`, `ipAddress`, `userAgent`, `rememberMe`, `expiresAt`, `revokedAt`.
- **`LoginActivity`**: `id`, `tenantId`, `userId` (nullable), `usernameAttempted`, `ipAddress`, `userAgent`, `succeeded`, `failureReason`, `createdAt`. (Also supports sliding-window IP throttling queries.)
- **`PasswordResetToken`**: `id`, `tenantId`, `userId`, `tokenHash` (SHA-256), `expiresAt` (1h), `usedAt`.
- **`EmployeeAttendance`**: `id`, `tenantId`, `branchId`, `userId`, `clockInAt`, `clockOutAt`, `notes`.

### 3.4 Catalog & Grocery Unit Conversions
- **`Category`**: `id`, `tenantId`, `parentId` (self-FK; cycle-checked), `name`, `nameAr`, `slug`, `sortOrder`, `isActive`.
- **`Brand`**: `id`, `tenantId`, `name`, `nameAr`, `logoUrl`, `isActive`.
- **`Unit`**: `id`, `tenantId`, `code` (`PCS`, `BOX`, `CTN`, `KG`, `G`, `L`, `ML`), `name`, `nameAr`, `symbol`, `isBaseUnit`, `precision`.
- **`Product`**: `id`, `tenantId`, `sku`, `primaryBarcode`, `name`, `nameAr`, `description`, `categoryId`, `brandId`, `baseUnitId`, `purchasePrice` (`DECIMAL(14,2)`), `costPrice` (`DECIMAL(14,2)`), `sellingPrice` (`DECIMAL(14,2)`), `taxRate` (`DECIMAL(5,2)`), `minStock` (`DECIMAL(12,3)`), `isBatchTracked`, `trackExpiry`, `expiryAlertDays`, `status` (`ACTIVE`, `INACTIVE`, `ARCHIVED`), `imageUrl`.
- **`ProductUnitConversion`**: `id`, `tenantId`, `productId`, `fromUnitId`, `toUnitId`, `conversionFactor` (`DECIMAL(12,4)` > 0, e.g. `1 CTN = 12 BOX`, `1 BOX = 24 PCS` -> `288 PCS`), `sellingPriceOverride` (nullable), `barcode` (optional unit-specific barcode).
- **`Barcode`**: `id`, `tenantId`, `productId`, `unitId` (nullable), `code` (unique per tenant), `isPrimary`.

### 3.5 Multi-Warehouse Inventory, Batches, Transfers & Stocktaking
- **`Batch`**: `id`, `tenantId`, `branchId`, `warehouseId`, `productId`, `batchNumber`, `manufacturingDate`, `expiryDate`, `unitCost` (`DECIMAL(14,2)`), `initialQuantity` (`DECIMAL(12,3)`), `remainingQuantity` (`DECIMAL(12,3)`), `receivedAt`. Indexed on `(tenantId, warehouseId, productId, expiryDate ASC)` for fast FEFO allocation.
- **`StockBalance`**: `id`, `tenantId`, `branchId`, `warehouseId`, `productId`, `quantityOnHand` (`DECIMAL(12,3)`), `reservedQuantity` (`DECIMAL(12,3)`), `averageCost` (`DECIMAL(14,4)`), `updatedAt`. Unique constraint: `(tenantId, warehouseId, productId)`.
- **`StockMovement`**: Immutable append-only ledger: `id`, `tenantId`, `branchId`, `warehouseId`, `productId`, `batchId` (nullable), `movementType` (`OPENING`, `PURCHASE`, `SALE`, `SALE_RETURN`, `PURCHASE_RETURN`, `ADJUSTMENT_IN`, `ADJUSTMENT_OUT`, `TRANSFER_OUT`, `TRANSFER_IN`, `EXPIRED_WRITE_OFF`), `quantityDelta` (`DECIMAL(12,3)`), `unitCost` (`DECIMAL(14,2)`), `balanceAfter` (`DECIMAL(12,3)`), `referenceType`, `referenceId`, `createdByUserId`, `createdAt`.
- **`StockAdjustment`**: `id`, `tenantId`, `branchId`, `warehouseId`, `adjustmentNumber` (`ADJ-000001`), `type` (`INCREASE`, `DECREASE`, `DAMAGE`, `EXPIRED`, `COUNT_VARIANCE`), `productId`, `batchId`, `quantity` (`DECIMAL(12,3)`), `reason`, `approvedByUserId`, `createdAt`.
- **`StockTransfer` & `StockTransferItem`**: Inter-warehouse / inter-branch stock movement workflow (`DRAFT` -> `IN_TRANSIT` -> `RECEIVED` / `CANCELLED`), emitting `TRANSFER_OUT` on dispatch and `TRANSFER_IN` on receipt.
- **`Stocktake` & `StocktakeItem`**: Cycle count / physical inventory sheets storing `systemQuantity`, `countedQuantity`, `varianceQuantity`, and upon approval generating `StockAdjustment` + `StockMovement` + GL inventory variance journal entries.

### 3.6 Procurement
- **`Supplier`**: `id`, `tenantId`, `code`, `name`, `nameAr`, `contactName`, `phone`, `email`, `taxNumber`, `address`, `paymentTermsDays`, `balance` (`DECIMAL(14,2)`), `isActive`.
- **`PurchaseOrder` & `PurchaseOrderItem`**: `poNumber`, `tenantId`, `branchId`, `warehouseId`, `supplierId`, `status` (`DRAFT`, `SENT`, `APPROVED`, `PARTIALLY_RECEIVED`, `RECEIVED`, `CANCELLED`, `CLOSED`), `expectedDate`, `orderedQty`, `receivedQty`, `unitId`, `conversionFactor`, `unitCost`.
- **`PurchaseInvoice` & `PurchaseInvoiceItem`**: Supports direct purchase or receiving against a PO with over-receipt guard, lot/expiry batch creation, weighted-average cost update, and AP credit/cash accounting posting.
- **`SupplierPayment`**: Records vendor settlements against payable balances / invoices.
- **`PurchaseReturn` & `PurchaseReturnItem`**: Vendor return workflow verifying quantity <= received minus prior returns, deducting via FEFO/batch reference, emitting `PURCHASE_RETURN` movements, and reducing AP balance.

### 3.7 POS, Cash Management & Sales
- **`CashRegister` & `CashShift`**: Terminal assignment, opening float, cash/card/credit movement totals, blind/declared closing cash count, cash variance (`counted - expected`), and shift close GL posting.
- **`Promotion`**: Time-bounded percentage/fixed discounts by product or category.
- **`SalesInvoice`**: `id`, `tenantId`, `branchId`, `warehouseId`, `cashShiftId`, `customerId` (nullable), `cashierId`, `invoiceNumber`, `clientId` (idempotency UUID), `status` (`HELD`, `COMPLETED`, `PARTIALLY_RETURNED`, `RETURNED`, `CANCELLED`), `isHeld`, `subtotal`, `discountAmount`, `taxAmount`, `totalAmount`, `paidAmount`, `creditAmount`, `createdAt`.
- **`SalesInvoiceItem`**: `productId`, `unitId`, `conversionFactor`, `batchId`, `quantity` (display unit), `baseQuantity` (`quantity * conversionFactor`), `unitPrice` (server snapshot), `costPrice` (COGS snapshot), `discountAmount`, `taxAmount`, `lineTotal`.
- **`SalesPayment`**: Supports split payments (`CASH`, `CARD`, `BANK_TRANSFER`, `CREDIT`, `LOYALTY`).
- **`SaleReturn` & `SaleReturnItem`**: `returnNumber`, `salesInvoiceId`, `originalItemId`, `quantity`, validates `quantity <= soldQty - previouslyReturnedQty`, restocks original batch (or new return batch), reverses revenue & COGS GL entries, and issues cash/customer-credit refund.

### 3.8 Customers & Loyalty
- **`CustomerGroup`**: Discount tiers and default credit policies per customer segment.
- **`Customer`**: `id`, `tenantId`, `branchId`, `groupId`, `code`, `name`, `phone`, `email`, `taxNumber`, `creditLimit`, `balance` (`DECIMAL(14,2)`), `balanceFrozen`, `loyaltyPoints`, `imagePath`, `isActive`.
- **`CustomerTransaction`**: Immutable AR ledger (`CHARGE`, `PAYMENT`, `RETURN_CREDIT`, `ADJUSTMENT`), storing `amount`, `balanceAfter`, `referenceType`, `referenceId`, `clientId`.
- **`DeletedKey`**: Stores deleted idempotency/outbox keys so replayed offline payloads return `DELETED_KEY` rather than recreating deleted records.
- **`LoyaltyProgram`, `LoyaltyTier`, `LoyaltyTransaction`**: Configurable earn/redeem points-per-currency rules (extending beyond Muafa Store's removed loyalty table).

### 3.9 Accounting, Expenses, Notifications & Sync
- **`Account`, `JournalEntry`, `JournalEntryLine`, `AccountingPeriod`**: Double-entry chart of accounts (`ASSET`, `LIABILITY`, `EQUITY`, `REVENUE`, `EXPENSE`), balanced journal entries (`SUM(debit) == SUM(credit)`), automated postings from sales/returns/purchases/adjustments/shifts/expenses, and period close locks.
- **`ExpenseCategory` & `Expense`**: Operating expenses linked to `Account` + `CashShift`/bank account with receipt notes.
- **`AuditLog`**: Captures `tenantId`, `branchId`, `userId`, `action`, `entityType`, `entityId`, `beforeJson`, `afterJson`, `ipAddress`, `createdAt`.
- **`Notification`**: Supports both rule-evaluated alerts (`LOW_STOCK`, `OUT_OF_STOCK`, `EXPIRING`, `EXPIRED`, `PENDING_PO`, `CREDIT_LIMIT`) deduplicated by `(tenantId, branchId, type, entityId)` and user-targeted operational notifications.
- **`OutboxEvent`, `InboxEvent`, `IdempotencyKey`, `SyncLog`, `SyncConflict`, `Device`, `BackupRecord`, `SystemSetting`**: Hybrid cloud/local replication and PostgreSQL `pg_dump` backup tracking.

---

## 4. Indexing & Performance Strategy

1. **Tenant Prefix Rule**: Composite indexes begin with `(tenantId, branchId, ...)` or `(tenantId, ...)` to match RLS predicates and prevent cross-tenant sequential scans.
2. **POS Lookup Hot Path**:
   - `Barcode(tenantId, code)` unique index for instant scanner resolution.
   - `Product(tenantId, sku)` and trigram/GIN search indexes on `(name, nameAr, sku)` for instant POS/global search.
3. **FEFO Allocation Hot Path**:
   - Partial index on `Batch(tenantId, warehouseId, productId, expiryDate ASC) WHERE remainingQuantity > 0`.
4. **Financial & Dashboard Analytics**:
   - Covering indexes on `SalesInvoice(tenantId, branchId, status, createdAt)` and `StockMovement(tenantId, warehouseId, createdAt)` for date-range revenue, profit margin, and valuation queries.
5. **Sync Polling & Idempotency**:
   - `OutboxEvent(tenantId, branchId, status, createdAt)` and `IdempotencyKey(tenantId, key)` unique index.
