# REST API & Swagger Specification — Universal Grocery ERP

**Base Prefix**: `/api/v1`  
**Swagger UI**: `/api/docs`  
**Authentication**: `Authorization: Bearer <accessToken>` + optional `X-Tenant-Id` / `X-Branch-Id` context headers validated against JWT `TenantMembership` claims.

## 1. Standard Conventions

### Response Envelope
- **Success**: Returns resource object or paginated wrapper `{ "data": [...], "meta": { "page": 1, "limit": 25, "total": 120 } }`.
- **Error**: `{ "statusCode": 400, "errorCode": "CREDIT_LIMIT_EXCEEDED", "message": "...", "details": {...}, "timestamp": "...", "path": "..." }`.

### Standard Error Codes
- `INVALID_CREDENTIALS`, `ACCOUNT_LOCKED`, `ACCOUNT_SUSPENDED`, `IP_RATE_LIMITED`, `MUST_CHANGE_PASSWORD`
- `TENANT_SUSPENDED`, `PLAN_ENTITLEMENT_REQUIRED`, `FORBIDDEN_BRANCH_SCOPE`
- `DUPLICATE_CLIENT_ID`, `DELETED_KEY`, `INSUFFICIENT_STOCK`, `BATCH_EXPIRED`, `OVER_RECEIPT`, `OVER_RETURN`, `CREDIT_LIMIT_EXCEEDED`, `BALANCE_FROZEN`, `UNBALANCED_JOURNAL`, `CLOSED_ACCOUNTING_PERIOD`, `SHIFT_NOT_OPEN`

---

## 2. Endpoint Groups

### 2.1 Authentication & Security (`/api/v1/auth`)
| Method | Path | Permission / Access | Description |
| :--- | :--- | :--- | :--- |
| `POST` | `/auth/login` | Public (IP throttled) | Verify password, check lockout/status, issue JWT + refresh `Session`, record `LoginActivity` |
| `POST` | `/auth/logout` | Authenticated | Revoke current `Session` |
| `POST` | `/auth/refresh` | Public (Refresh token) | Rotate session refresh token |
| `GET` | `/auth/me` | Authenticated | Current user profile, active tenant/branch, flattened permissions, subscription entitlements |
| `POST` | `/auth/switch-context` | Authenticated | Switch active `companyId` / `branchId` (validated against `TenantMembership`) |
| `POST` | `/auth/change-password` | Authenticated | Verify current password, update hash, clear `mustChangePassword`, invalidate other sessions |
| `POST` | `/auth/forgot-password` | Public | Generate SHA-256 `PasswordResetToken` (1h TTL) |
| `POST` | `/auth/reset-password` | Public | Verify token & set new password |
| `GET` | `/auth/login-activity` | `users.view` | Paginated login attempts and IP throttle audit |

### 2.2 Multi-Tenancy, Subscriptions & Organization (`/api/v1/tenants`, `/api/v1/org`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `POST` | `/tenants/register` | Public / Platform Admin | Provision new `Tenant`, `Company`, default `Branch` + `Warehouse`, seed Chart of Accounts & roles |
| `GET` | `/tenants/current` | Authenticated | Current tenant details, active plan limits, usage counters |
| `GET` | `/plans` | Public / Authenticated | Available `SubscriptionPlan` tiers and entitlements |
| `POST` | `/tenants/subscription` | `settings.manage` | Upgrade/downgrade subscription plan |
| `GET` | `/org/companies` | `org.view` | List companies in tenant |
| `POST`/`PATCH` | `/org/companies` | `org.manage` | Create/update company |
| `GET`/`POST`/`PATCH` | `/org/branches` | `org.view` / `org.manage` | List/create/update branches (enforces plan `maxBranches`) |
| `GET`/`POST`/`PATCH` | `/org/warehouses` | `org.view` / `org.manage` | List/create/update warehouses scoped to branch (enforces `maxWarehouses`) |

### 2.3 RBAC, Users & Workforce (`/api/v1/users`, `/api/v1/roles`, `/api/v1/workforce`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST`/`PATCH` | `/users` | `users.view` / `users.manage` | User CRUD, status activation/suspension, unlock, branch scope |
| `POST` | `/users/:id/reset-password` | `users.manage` | Admin temporary reset setting `mustChangePassword = true` |
| `GET`/`POST`/`PATCH`/`DELETE` | `/roles` | `roles.manage` | List baseline + custom roles and update `RolePermission` matrix |
| `GET` | `/permissions` | `roles.view` | Full permission taxonomy |
| `POST` | `/workforce/attendance/clock-in` | `attendance.manage` | Clock in at active branch |
| `POST` | `/workforce/attendance/clock-out` | `attendance.manage` | Clock out and compute hours |
| `GET` | `/workforce/attendance` | `attendance.view` | Attendance sheet by branch & date range |

### 2.4 Catalog, Categories, Brands & Units (`/api/v1/catalog`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST`/`PATCH`/`DELETE` | `/catalog/categories` | `products.view` / `products.manage` | Nested category tree with cycle-prevention guard |
| `GET`/`POST`/`PATCH`/`DELETE` | `/catalog/brands` | `products.view` / `products.manage` | Brand CRUD |
| `GET`/`POST`/`PATCH` | `/catalog/units` | `products.view` / `products.manage` | Unit definitions (`PCS`, `BOX`, `CTN`, `KG`, `G`, `L`, `ML`) |
| `GET`/`POST`/`PATCH` | `/catalog/products` | `products.view` / `products.manage` | Multilingual (`nameAr`, `nameEn`), SKU, multiple barcodes, pricing, expiry settings |
| `GET` | `/catalog/products/barcode/:code` | `pos.sell` | Fast barcode + unit conversion resolution for POS scanner |
| `POST`/`DELETE` | `/catalog/products/:id/conversions` | `products.manage` | Manage unit conversion rules (`1 CTN = 12 BOX`) |
| `POST` | `/catalog/products/import` | `products.import` | Bulk CSV/Excel import with transactional validation |
| `GET` | `/catalog/products/export` | `products.export` | CSV/Excel export respecting filters |

### 2.5 Inventory, Batches, Transfers & Stocktaking (`/api/v1/inventory`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/inventory/balances` | `inventory.view` | Warehouse stock balances, valuation, low/out-of-stock filters |
| `GET` | `/inventory/movements` | `inventory.view` | Immutable stock movement ledger filtered by warehouse, product, type, date |
| `GET` | `/inventory/batches` | `inventory.view` | Batch/lot list sorted by FEFO (`expiryDate ASC`) + expiring/expired status |
| `POST` | `/inventory/adjustments` | `inventory.adjust` | Create `StockAdjustment` (`ADJ-%06d`) -> `StockMovement` + GL entry |
| `GET`/`POST` | `/inventory/transfers` | `inventory.transfer` | Create inter-warehouse/inter-branch `StockTransfer` (`DRAFT` -> `IN_TRANSIT`) |
| `POST` | `/inventory/transfers/:id/dispatch` | `inventory.transfer` | Deduct source warehouse (`TRANSFER_OUT`) |
| `POST` | `/inventory/transfers/:id/receive` | `inventory.transfer` | Receive at destination warehouse (`TRANSFER_IN`) |
| `GET`/`POST` | `/inventory/stocktakes` | `inventory.stocktake` | Start physical stocktake snapshot |
| `PATCH` | `/inventory/stocktakes/:id/counts` | `inventory.stocktake` | Submit physical counts |
| `POST` | `/inventory/stocktakes/:id/post` | `inventory.stocktake` | Post variances via `StockAdjustment` + GL variance journal |

### 2.6 Procurement (`/api/v1/procurement`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST`/`PATCH` | `/procurement/suppliers` | `suppliers.view` / `suppliers.manage` | Supplier directory + AP balances |
| `GET`/`POST`/`PATCH` | `/procurement/purchase-orders` | `purchases.manage` | Create/update PO (`DRAFT`, `SENT`, `APPROVED`, `CANCELLED`, `CLOSED`) |
| `POST` | `/procurement/purchase-orders/:id/receive` | `purchases.receive` | Partial/full goods receiving (`OVER_RECEIPT` blocked), unit conversion -> base qty, batch creation, `PURCHASE` movement, weighted average cost & GL AP entry |
| `GET`/`POST` | `/procurement/invoices` | `purchases.view` / `purchases.manage` | Direct purchase invoices |
| `POST` | `/procurement/suppliers/:id/payments` | `purchases.pay` | Settle supplier balance / invoice (`DR AP / CR Cash or Bank`) |
| `GET`/`POST` | `/procurement/returns` | `purchases.return` | Purchase returns (`OVER_RETURN` blocked), FEFO/batch deduction, `PURCHASE_RETURN` movement & GL reversal |

### 2.7 POS, Cash Shifts & Sales (`/api/v1/pos`, `/api/v1/sales`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST` | `/pos/registers` | `cash.view` / `cash.manage` | Cash register CRUD per branch |
| `POST` | `/pos/shifts/open` | `pos.sell` | Open cash shift with opening float |
| `POST` | `/pos/shifts/:id/close` | `pos.sell` | Close shift with counted cash, compute variance, post shift journal |
| `GET` | `/pos/shifts/current` | `pos.sell` | Active shift for current user/register |
| `POST` | `/sales` | `pos.sell` | Execute sale (`clientId` idempotency, server pricing, unit conversion, FEFO batch deduction, split payment, customer credit validation, GL revenue+COGS posting) |
| `POST` | `/sales/hold` | `pos.sell` | Park/hold cart without deducting inventory |
| `POST` | `/sales/:id/resume` | `pos.sell` | Resume and complete held sale |
| `POST` | `/sales/:id/cancel` | `sales.cancel` | Void/cancel sale, restore original batches & reverse GL |
| `POST` | `/sales/:id/returns` | `sales.return` | Process partial/full return (`qty <= sold - returned`), restock batches & reverse GL |
| `GET` | `/sales` / `/sales/:id` | `sales.view` | Query receipts, items, payments, returns |

### 2.8 Customers & Loyalty (`/api/v1/customers`, `/api/v1/loyalty`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST`/`PATCH` | `/customers/groups` | `customers.manage` | Customer groups and pricing tiers |
| `GET`/`POST`/`PATCH` | `/customers` | `customers.view` / `customers.manage` | Customer CRUD, credit limit, `balanceFrozen` toggle |
| `GET` | `/customers/:id/statement` | `customers.view` | Immutable AR ledger (`CustomerTransaction`) with running `balanceAfter` |
| `POST` | `/customers/:id/payments` | `customers.collect` | Record payment (`clientId` idempotent, `DeletedKey` check, `DR Cash / CR AR`) |
| `GET`/`POST` | `/loyalty/programs` & `/loyalty/transactions` | `loyalty.manage` / `pos.sell` | Configure point rules and adjust/redeem loyalty points |

### 2.9 Accounting, Expenses, Dashboard & Reports (`/api/v1/accounting`, `/api/v1/reports`, `/api/v1/dashboard`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET`/`POST`/`PATCH` | `/accounting/accounts` | `accounting.view` / `accounting.manage` | Hierarchical Chart of Accounts |
| `GET`/`POST` | `/accounting/journal-entries` | `accounting.journal` | Balanced double-entry journals (`SUM(debit) == SUM(credit)`) |
| `POST` | `/accounting/periods/:id/close` | `accounting.close` | Lock accounting period |
| `GET`/`POST` | `/accounting/expenses` & `/accounting/expense-categories` | `expenses.manage` | Operating expenses + auto GL entry |
| `GET` | `/accounting/reports/trial-balance` | `accounting.reports` | Account-level debit/credit balances |
| `GET` | `/accounting/reports/income-statement` | `accounting.reports` | Revenue - COGS - Expenses P&L |
| `GET` | `/accounting/reports/balance-sheet` | `accounting.reports` | Assets = Liabilities + Equity |
| `GET` | `/dashboard/overview` | `dashboard.view` | Real DB KPIs, revenue/profit trends, category split, payment breakdown, top products, stock/expiry alerts, active shifts |
| `GET` | `/reports/:type` & `/reports/:type/export` | `reports.view` / `reports.export` | Sales summary, daily buckets, by cashier, profit margin, inventory valuation, tax summary; PDF/Excel/CSV export |

### 2.10 Notifications, Global Search, System, Backups & Sync (`/api/v1/notifications`, `/api/v1/search`, `/api/v1/system`, `/api/v1/sync`)
| Method | Path | Permission | Description |
| :--- | :--- | :--- | :--- |
| `GET` | `/notifications` | Authenticated | Condition + operation alerts filtered by user/branch |
| `POST` | `/notifications/:id/read` & `/read-all` | Authenticated | Mark notifications read |
| `GET` | `/search?q=...` | Authenticated | Cross-entity global search (products, barcodes, invoices, customers, suppliers) scoped by permissions |
| `GET` | `/system/audit-logs` | `audit.view` | Filterable audit trail |
| `GET`/`PATCH` | `/system/settings` | `settings.manage` | Store/tax/POS/receipt settings |
| `POST`/`GET` | `/system/backups` & `/backups/:id/download` | `backups.manage` | Trigger `pg_dump` backup & stream file safely |
| `POST` | `/sync/push` & `GET` `/sync/pull` | `sync.access` | Idempotent offline/branch outbox batch push and delta snapshot pull |
| `GET`/`POST` | `/sync/conflicts/:id/resolve` | `sync.manage` | Inspect and resolve flagged sync conflicts |
