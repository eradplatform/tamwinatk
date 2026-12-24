# Testing Strategy & Workflow Verification Matrix — Universal Grocery ERP

## 1. Testing Philosophy & Standards

1. **Real Database Execution**: Critical transactional flows (FEFO allocation, inventory movements, sales returns, PO receiving, double-entry GL, multi-tenant RLS, offline replay) MUST run automated integration/E2E tests against a real PostgreSQL instance rather than relying solely on mocked repositories.
2. **Muafa Store Smoke Parity + Expansion**: Every behavior covered by Muafa Store's 7 smoke scripts (`154` checks via `scripts/test-all.ts`) is converted into deterministic NestJS Jest integration/E2E tests plus Flutter unit/widget/integration tests covering all 22 core grocery workflows.
3. **Zero Silent Skips**: CI / verification requires 100% pass rate on executed unit, integration, and widget suites; skipped tests are flagged as incomplete.

---

## 2. Test Pyramid & Suites

| Layer | Framework & Location | Scope |
| :--- | :--- | :--- |
| **Backend Unit Tests** | Jest (`apps/backend/src/**/*.spec.ts`) | Exact `Decimal` money/quantity rounding, unit conversion validation, password hashing/IP throttle window math, RBAC matrix checks, notification deduplication |
| **Backend Integration / E2E** | Jest + Supertest + PostgreSQL (`apps/backend/test/*.e2e-spec.ts`) | Full HTTP + Prisma + `Serializable` transaction tests across all 22 business workflows, concurrent FEFO race conditions, PostgreSQL RLS tenant isolation |
| **Flutter Unit & State Tests** | `flutter test` (`apps/flutter_app/test/unit/`) | Riverpod state notifiers, POS cart exact decimal totals, multi-unit price/qty calculations, Drift offline outbox queue & permanent error state transitions |
| **Flutter Widget & Responsive Tests** | `flutter test` (`apps/flutter_app/test/widget/`) | Enterprise shell (collapsible sidebar, top bar selectors), Arabic RTL + English LTR, light/dark theme tokens, POS barcode flow, empty/loading/error states |
| **Static Analysis & Build** | `npm run build`, `npm test`, `flutter analyze`, `flutter build web` | Zero TypeScript errors, zero Dart analyzer errors, clean production bundles |

---

## 3. Mandatory 22-Workflow Verification Matrix

| # | Workflow | Required Automated Assertions |
| :-: | :--- | :--- |
| **1** | **Authentication & Session** | Valid login issues JWT + active `Session`; wrong password increments `failedLoginAttempts` & logs `LoginActivity`; threshold locks account (`ACCOUNT_LOCKED`); >20 IP fails/10m triggers `IP_RATE_LIMITED`; suspended user blocked; logout revokes session; password reset token expires in 1h and clears `mustChangePassword`. |
| **2** | **RBAC & Tenant/Branch Isolation** | `CASHIER` rejected (`403`) on `inventory.adjust` and `accounting.journal`; custom role respects toggled permissions; Tenant A token + `X-Tenant-Id: Tenant B` rejected at guard & returns 0 rows under PostgreSQL RLS; branch-scoped manager blocked on unassigned branch. |
| **3** | **Product CRUD & Multi-Barcodes** | Multilingual `nameAr`/`nameEn`, duplicate SKU/barcode within same tenant rejected, distinct tenants allowed same SKU, archive preserves historical invoice joins. |
| **4** | **Nested Categories & Brands** | Creating/re-parenting category pointing to own descendant fails with cycle guard; brand assignment and active filtering verified. |
| **5** | **Grocery Unit Conversions** | `1 Carton = 12 Boxes`, `1 Box = 24 Pieces`; zero/negative conversion rejected; selling `1 Box` deducts `24.000` base pieces from `StockBalance` and records conversion snapshot on `SalesInvoiceItem`. |
| **6** | **Product Import & Export** | CSV/Excel bulk import validates unit conversions/prices atomically (rolls back bad batch); export outputs exact decimal prices matching DB rows. |
| **7** | **Inventory Movement Invariant** | Opening stock, purchase, sale, sale return, purchase return, adjustment, transfer out/in, and stocktake variance all create `StockMovement` rows whose sum equals `StockBalance.quantityOnHand`. |
| **8** | **FEFO Batch Allocation** | Receiving two batches (`EXP 2026-06-01` qty 5, `EXP 2026-09-01` qty 10) and selling qty 7 deducts 5 from June batch (drops to 0) and 2 from September batch (8 remaining). Expired batch blocked from sale (`BATCH_EXPIRED`). |
| **9** | **Concurrent POS Stock Race** | Parallel checkout requests for last available units run safely under `Serializable` isolation: one succeeds, competing checkout fails cleanly with `INSUFFICIENT_STOCK` without negative batch balance. |
| **10** | **POS Split Payments & Credit Sale** | Mixed Cash + Card + Credit sale stores `SalesPayment` splits accurately, increases `Customer.balance`, enforces `creditLimit` and `balanceFrozen` (`CREDIT_LIMIT_EXCEEDED`, `BALANCE_FROZEN`). |
| **11** | **Held & Cancelled Sales** | Holding a sale (`isHeld=true`) saves cart without deducting `StockBalance` or posting GL; resuming completes deduction; cancelling reverses stock batches and GL entries idempotently. |
| **12** | **Sales Returns Cap & Restock** | Returning 3 of 5 sold units succeeds and restocks original batch; attempting to return another 3 (`3 + 3 > 5`) fails with `OVER_RETURN`; restocked items appear in batch balance and reverse revenue/COGS GL. |
| **13** | **Cash Register & Shift Reconciliation** | Cannot complete cash sale without active `CashShift` (`SHIFT_NOT_OPEN`); closing shift computes `counted - expected` cash variance accurately and posts shift GL settlement. |
| **14** | **PO Lifecycle & Partial Receiving** | PO `DRAFT -> SENT -> APPROVED -> PARTIALLY_RECEIVED -> RECEIVED`; receiving > remaining PO qty blocked (`OVER_RECEIPT`); unit conversion applies to stock balance & weighted average cost updates properly. |
| **15** | **Purchase Returns & Supplier Payments** | Returning received items > `(received - returned)` blocked (`OVER_RETURN`); valid return deducts FEFO/target batch, decreases AP balance; supplier payment reduces AP balance with `DR AP / CR Cash or Bank`. |
| **16** | **Customer Ledger & `DeletedKey`** | Customer payments append immutable `CustomerTransaction` with exact `balanceAfter`; duplicate submission within 6h handled cleanly; deleted client key recorded in `DeletedKey` causes replay to return `DELETED_KEY`. |
| **17** | **Loyalty Earn & Redeem** | Completed sale awards points per `LoyaltyProgram` rate; redeeming points creates negative `LoyaltyTransaction` and applies capped discount; cancelled/returned sale reverses unearned points. |
| **18** | **Inter-Branch Stock Transfer** | Dispatch deducts source warehouse (`TRANSFER_OUT`), receipt credits destination warehouse (`TRANSFER_IN`); double-receipt rejected; valuation balances stay consistent across tenant. |
| **19** | **Physical Stocktaking** | Stocktake captures expected snapshot; physical variance generates `StockAdjustment` + `StockMovement` + GL inventory shrinkage/gain journal entry. |
| **20** | **Double-Entry GL, Expenses & Period Close** | Every `JournalEntry` enforces `SUM(debit) == SUM(credit)` (`UNBALANCED_JOURNAL`); Income Statement & Balance Sheet match underlying sales/COGS/expenses; posting into closed `AccountingPeriod` fails (`CLOSED_ACCOUNTING_PERIOD`). |
| **21** | **Notifications, Search & Backups** | Low-stock/out-of-stock/expiring/credit-limit alerts generated and deduplicated by `(type, entityId)`; global search enforces user RBAC; backup job invokes sanitized `pg_dump` and logs `BackupRecord`. |
| **22** | **Offline Outbox & Hybrid Sync** | Offline Drift queue stores `SALE`/`CUSTOMER_TXN` with `clientId`; reconnect replay creates invoice once (repeat `clientId` returns idempotent success); `CREDIT_LIMIT_EXCEEDED` enters `FAILED_PERMANENT`; Branch Outbox -> Cloud Inbox replicates without duplicate application. |

---

## 4. Test Execution Commands

```powershell
# Backend build & unit + e2e suite (apps/backend)
cd apps/backend
npm run build
npm test
npm run test:e2e

# Flutter static analysis, unit/widget tests & web build (apps/flutter_app)
cd apps/flutter_app
flutter analyze
flutter test
flutter build web --release
```
