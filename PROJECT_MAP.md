# PROJECT_MAP — Universal Grocery ERP

> Single source of truth for architecture, flow, and delivery state.
> Updated: 2026-12-12 (Phase 9 complete)

---

## [TECH_STACK]

### Locked baseline (do not upgrade during feature execution)

| Layer | Technology | Version | Notes |
| :--- | :--- | :--- | :--- |
| Runtime | Node.js | 22.18.0 | Verified `node -v` |
| Backend | NestJS | ^10.4.15 | Guards, DTO validation, Swagger |
| ORM | Prisma Client / CLI | ^5.22.0 | PostgreSQL provider |
| Database | PostgreSQL | 16 (Docker image) | Local dev DB on `localhost:5432` |
| Auth | passport-jwt + bcrypt + google-auth-library | ^4.0.1 / ^5.1.1 / ^11.4.0 | JWT access + rotating refresh sessions; Google ID token sign-in |
| Validation | class-validator / class-transformer | ^0.14.1 / ^0.5.1 | Global `ValidationPipe` |
| Frontend | Flutter / Dart | SDK `>=3.5.0 <4.0.0` | Windows, Android, iOS, Web |
| State | flutter_riverpod | ^2.6.1 | Providers per feature |
| Routing | go_router | ^14.6.2 | Auth redirects + shell routes |
| HTTP | dio | ^5.7.0 | JWT + tenant/branch + idempotency interceptors |
| Local DB | drift + sqlite3_flutter_libs | ^2.22.1 / ^0.5.28 | Offline-first SQLite |
| Charts | fl_chart | ^0.70.2 | BI dashboard |
| Container | Docker Compose | PostgreSQL + backend + Nginx | `docker/docker-compose.yml` |

### Version policy
- Keep installed versions working. New dependencies only when a phase cannot be
  completed without them; record the exact stable version here before use.
- No deprecated packages. No speculative upgrades.

---

## [SYSTEM_FLOW]

### 1. Identity & workspace
1. `POST /api/v1/auth/login` → JWT access token + rotating refresh token + session.
   `POST /api/v1/auth/google` and `/auth/google/register` verify a Google ID token
   first, then issue the same session.
2. Every request carries `Authorization`, `X-Tenant-Id`, `X-Branch-Id`.
3. JWT strategy re-validates live user, status, and session on every request.
4. `GET /companies/current` hydrates company → branches → warehouses.

### 2. Catalog → Inventory
1. Product created with base unit, optional brand/category, batch flags, min stock.
2. Purchases / stocktakes / transfers / adjustments append immutable `StockMovement`
   rows and atomically update `StockBalance` (never overwrite concurrent deltas).
3. Batch-tracked stock is consumed **FEFO** (earliest expiry, then oldest receipt).
4. Sales reject insufficient stock; held carts never touch stock.

### 3. Sales (POS)
1. `POST /sales` creates invoice + items + split payments in one ACID transaction.
2. Posted sales deduct stock, consume FEFO batches, and increase customer receivable
   when underpaid or `CREDIT` is used.
3. Returns restore stock (batch-aware) with per-line quantity caps against the
   original invoice.
4. Held carts are drafts; resuming reuses the same invoice on checkout.
5. Every customer balance or loyalty change appends an immutable `CustomerTransaction`;
   credit sales above the customer `creditLimit` are rejected.
6. Customer groups are assignable; loyalty earn/redeem never drives points negative.

### 4. Procurement
1. Purchase order: `DRAFT → SUBMITTED → APPROVED → PARTIALLY_RECEIVED → RECEIVED`
   (plus `CANCELLED`).
2. Receiving creates/updates batches and stock movements; over-receipt is rejected.
3. Supplier payable increases by unpaid received amount; payments reduce it.
4. Purchase returns are capped per line by previously received quantity.

### 5. Finance
1. Every posted financial event produces balanced double-entry journal lines
   (debit = credit > 0).
2. Expenses/income post to the configured GL account.
3. Period close locks journal dates inside the closed range.
4. Reports: trial balance, P&L, balance sheet, plus the eight-family reports
   workspace (`/reports/:type`) with date range, branch scope and CSV export.

### 6. Offline sync
1. Device registers → receives `deviceId`.
2. Client pushes outbox batches with `idempotencyKey`; server replays `POS_SALE`.
3. Server returns per-item `ACKED|FAILED` and persists `SyncLog`.
4. Client pulls deltas since cursor (`products`, `categories`, `customers`,
   `promotions`, `stockBalances`).

### 7. Governance
1. Every sensitive mutation writes `AuditLog` with actor, tenant, entity, before/after.
2. Notifications are user-scoped and deduplicated.
3. Backups list/create/verify via `BackupService`.

---

## [ARCHITECTURE]

### Backend (`apps/backend/src`)
```
auth/          JWT, guards, RBAC taxonomy, sessions, password lifecycle
tenants/       SaaS provisioning, plans, quotas, RLS helpers
organization/  Company → Branch → Warehouse hierarchy
products/      Product, nested Category, Brand, Unit, Barcode, conversions, CSV
inventory/     StockBalance, StockMovement, Batch/FEFO, Transfers, Stocktakes
purchasing/    Suppliers, PO workflow, receiving, purchase returns
sales/         POS checkout, held carts, split payments, returns, cancellations
cash-register/ Registers + cashier shifts and reconciliation
customers/     Customers, credit ledger, groups, loyalty
accounting/    Chart of accounts, journals, expenses, periods, financial reports
dashboard/     KPIs, BI analytics, and CSV
reports/       Eight report families (sales, purchases, profit, inventory,
               customers, suppliers, expenses, summary) + CSV export
sync/          Device registration, idempotent push, delta pull
admin/         Users, roles, attendance, notifications, audit, settings, backups
prisma/        PrismaService + tenant-context transaction helper
```
- Domain-driven modules; one controller + one service + DTOs per domain.
- Shared logic only when reused: `InventoryService` owns stock ledger primitives
  used by sales/purchasing/transfers/stocktakes.
- No micro-files: DTOs grouped per module; constants grouped per domain.

### Frontend (`apps/flutter_app/lib`)
```
core/           design_system, network, router, theme, l10n, database, sync
features/       auth, dashboard, products, inventory, pos, purchasing,
                customers, accounting, settings, sync_monitor
```
- Every screen consumes the shared `design_system` barrel.
- API access only through the configured `dioProvider` (auth/tenant headers).

### Logging strategy (non-blocking)
- Business/audit events: `AuditLog` table, written inside the same transaction as
  the mutation so audit and data cannot diverge.
- Operational errors: NestJS `Logger` (stderr, no external sink, zero network I/O).
- No synchronous remote log shipping in request paths.

### Multi-tenancy
- All business queries are scoped by `companyId` from the verified JWT.
- Tenant-scoped tables also carry `tenantId` and PostgreSQL RLS policies.
- New inventory sub-ledgers are company-scoped through their warehouse/company FK.

---

## [MILESTONES — VERIFIABLE GOALS]

### Phase 4 — Multi-Warehouse Inventory, FEFO, Transfers, Stocktaking (COMPLETED 2026-12-06)
**Success criteria**
1. `StockTransfer` + `Stocktake` Prisma models exist; `prisma db push` succeeds.
2. `POST /inventory/transfers` moves stock out of source atomically and creates a
   `TRANSFER_OUT` movement; receiving creates `TRANSFER_IN` at destination.
3. Transfer rejects: same source/destination, foreign warehouse, non-positive qty,
   insufficient stock; receiving twice is rejected.
4. `POST /inventory/stocktakes` snapshots system quantity, stores counted quantity
   and variance, posts `ADJUSTMENT_IN/OUT` movements, and leaves balance == counted.
5. Selling a batch-tracked product consumes batches ordered by expiry (nulls last),
   then oldest receipt; split batches produce one movement per batch.
6. Selling more than available stock fails with `INSUFFICIENT_STOCK`.
7. Jest: all previous suites pass + new inventory FEFO/transfer/stocktake tests pass.

### Phase 5 — Procurement: PO 7-state workflow, receiving, returns (COMPLETED 2026-12-06)
**Success criteria**
1. `PurchaseOrder` + items with status enum `DRAFT, SUBMITTED, APPROVED,
   PARTIALLY_RECEIVED, RECEIVED, CANCELLED` and a legal transition guard.
2. Approve → receive creates purchase invoice + batches + stock movements.
3. Over-receipt beyond ordered quantity is rejected.
4. Purchase return is capped per line by received quantity (`OVER_RETURN`).

### Phase 6 — POS hardening (COMPLETED 2026-12-06)
**Success criteria**
1. Sales cancellation reverses stock and receivable exactly once.
2. Held cart can be resumed and posted without duplication.
3. Sales return validates per-line cap against original invoice quantity.
4. Cash shift close computes expected cash including cash returns.

### Phase 7 — Customers, credit ledger, groups, loyalty (COMPLETED 2026-12-06)
**Success criteria**
1. Every customer balance change writes an immutable `CustomerTransaction`.
2. Credit sales exceeding `creditLimit` are rejected.
3. Customer groups exist and are assignable.
4. Loyalty earn/redeem is transactional and points never go negative.

### Phase 8 — Accounting periods and financial statements (COMPLETED 2026-12-12)
**Success criteria**
1. `AccountingPeriod` open/close; posting into a closed period is rejected.
2. `GET /accounting/profit-loss` and `/balance-sheet` derive from journal lines.
3. Sales/purchase/expense flows produce balanced journal entries.

### Phase 9 — Offline sync completion (COMPLETED 2026-12-12)
**Success criteria**
1. Outbox push handles sale, stock adjustment, and customer payment idempotently.
2. Pull cursor is monotonic and returns tombstones (`deletedAt`).
3. Flutter Drift queue persists across restart and drains on reconnect.

### Phase 10 — Workforce, notifications, search, audit, backups
**Success criteria**
1. Attendance clock-in/out enforces one open record per user.
2. Notifications dedupe by type + entity and can be marked read in bulk.
3. Global search returns products, customers, invoices, suppliers.
4. Backup list/create/verify endpoints tested; audit logs filterable.
5. Full backend test suite + Flutter analyze/test pass.

---

## [ORPHANS & PENDING]

| Item | Phase | State |
| :--- | :---: | :--- |
| Attendance clock-in / clock-out | 10 | Pending |
| Global search (products, customers, invoices, suppliers) | 10 | Pending |
| Bulk notification read | 10 | Pending |
| Request timing interceptor (non-blocking logging) | 10 | Pending |
| PDF/XLSX export for the reports workspace (CSV is live) | 10 | Pending |
| Google sign-in on Windows EXE needs a Desktop OAuth client + two build defines | 10 | Ready, not run |


---

## [STATE LOG]

- 2026-12-06 — Baseline verified: 11 Jest suites / 29 tests passing; PG reachable.
- 2026-12-06 — PROJECT_MAP created; Phase 4 execution started.
- 2026-12-06 — Phase 4 complete: StockTransfer/Stocktake schema pushed; FEFO ledger
  primitives in InventoryService; sales checkout consumes batches FEFO and restores
  them on returns; transfers/receive/cancel and stocktake reconciliation endpoints;
  Flutter inventory workspace tabs (balances, batches, transfers, stocktake, expiry).
  Verified: backend 11 suites / 43 tests, `nest build`, `flutter analyze` clean,
  `flutter test` 8 passing, `flutter build web --release` succeeded.
- 2026-12-06 — Phase 5 starting: PO lifecycle (7 states), receiving, per-line return caps.
- 2026-12-06 — Phase 5 complete: PurchaseOrder/PurchaseOrderItem schema + purchaseOrderId
  link on invoices; guarded DRAFT→SUBMITTED→APPROVED→PARTIALLY_RECEIVED→RECEIVED
  transitions; atomic over-receipt rejection; receiving creates supplier invoice,
  batches, PURCHASE_IN movements and payables; partial/full returns capped per product
  line with `OVER_RETURN` and batch-aware FEFO deductions. Direct purchases refactored
  onto `InventoryService.postStockMovement`. Flutter procurement workspace tabs
  (orders/invoices/suppliers) with create, submit, approve, receive, cancel, and
  capped return dialogs. Verified: backend 11 suites / 55 tests, `nest build`,
  Prisma query shapes against PostgreSQL, `flutter analyze` clean, `flutter test`
  8 passing, `flutter build web --release` succeeded.
- 2026-12-06 — Phase 6 starting: sales cancellation reversal, held cart resume,
  return caps, and shift cash reconciliation.
- 2026-12-06 — Phase 6 complete: `InventoryService.restoreStock` shared reversal
  primitive; `POST /sales/:id/cancel` claims CANCELLED atomically, restores only
  unreturned units batch-aware (reconstructed from SALE_OUT movements), and reverses
  the remaining receivable; `POST /sales/:id/resume` claims held carts atomically so
  stock/payments post exactly once; returns now cap per product against sold minus
  prior returns (`OVER_RETURN`), reuse original line price/discount/tax, and restore
  stock into the original batches. Cash-shift close already nets cash returns.
  Verified: backend 11 suites / 64 tests, `nest build`, `flutter analyze` clean,
  `flutter test` 8 passing, `flutter build web --release` succeeded.
- 2026-12-06 — Phase 7 starting: customer ledger, credit limits, groups, loyalty.
- 2026-12-06 — Phase 7 complete: `CustomerGroup` + assignable `groupId`; immutable
  `CustomerTransaction` ledger with balanceAfter/loyaltyAfter; centralized
  `CustomersService.applyBalanceChange` now backs sale credit, held-resume credit,
  return credit, cancellation reversal, account payments, and loyalty earn/redeem;
  credit sales over `creditLimit` throw `CREDIT_LIMIT_EXCEEDED`; redemption throws
  `INSUFFICIENT_LOYALTY_POINTS` instead of going negative. Endpoints for groups,
  assignment, payments, and loyalty. Verified: backend 12 suites / 75 tests,
  `nest build`, Prisma query shapes against PostgreSQL.
- 2026-12-06 — Phase 8 starting: accounting periods and financial statements.
- 2026-12-12 — Phase 8 verified complete: `AccountingPeriod` open/close/reopen with
  atomic status claims, overlap and duplicate-name rejection, and a closed-period
  posting gate (`ACCOUNTING_PERIOD_CLOSED`); `GET /accounting/profit-loss` and
  `/balance-sheet` derive from journal lines with retained earnings and a
  `balanced` flag; sales checkout, held resume, returns, cancellation, purchase
  invoices/returns, and expenses/income all post balanced system-role journals.
  Flutter `features/accounting` screen present. Verified: backend 13 suites /
  98 tests passing, `npx jest` green on 2026-12-12.
- 2026-12-12 — Phase 9 complete: `/sync/push` now replays `STOCK_ADJUSTMENT`
  items through `InventoryService.adjustStock` after checking that the product
  and warehouse belong to the pushing company (`INVALID_PRODUCT` /
  `INVALID_WAREHOUSE`), and duplicate keys return the cached ACK without a
  second posting. `/sync/pull` returns a cursor that is the newest pulled row
  timestamp floored by the previous cursor (never backwards) and lists soft-
  deleted products plus `DeletedKey` rows in `deltas.tombstones`. Flutter:
  `appDatabaseProvider` opens the Drift DB; `SyncStatusNotifier.enqueueOutbox`
  writes to `sync_outbox` before returning, `applyPushResults` deletes ACKED
  rows and persists retry/quarantine status, `restoreFromDisk` rehydrates the
  queue on start, and `GroceryErpApp` listens to `connectivity_plus` to drain
  the queue on reconnect. POS checkout now persists a real `POS_SALE` outbox
  row. Verified: backend 13 suites / 101 tests + `nest build`; `flutter test`
  43 passing; `flutter analyze` clean except one pre-existing
  `unnecessary_brace_in_string_interps` info in `workforce_screen.dart`.
- 2026-12-12 — Local stack made live: PostgreSQL 16 on `localhost:5432`,
  `node dist/main` with `PORT=3000` (health and `POST /auth/login` verified),
  Flutter web release served at `http://127.0.0.1:8085`. Added `web/sqlite3.wasm`
  and `web/drift_worker.js` so the Drift web connection can open; without them
  the web build logs 404 and a WebAssembly compile error. Note: `flutter build
  web` did not copy these two files into `build/web`, so they are copied by hand
  after each build.
- 2026-12-12 — Add Warehouse moved to a shared form: new
  `features/inventory/presentation/warehouse_form.dart` holds `AddWarehouseDialog`
  and `showAddWarehouseDialog` (loads branches, POSTs `/warehouses`, refreshes
  `warehousesListProvider` + `inventoryWarehousesProvider`, shows the toast).
  `/inventory` now has an `Add Warehouse` button in its header (key
  `inventory-add-warehouse`) next to New Transfer; `/warehouses` reuses the same
  helper. Verified: `flutter analyze` clean (same one pre-existing info),
  `flutter test` 43 passing, `flutter build web --release` succeeded and the two
  Drift web files copied into `build/web`.
- 2026-12-12 — Warehouse form simplified to one field: `Add Warehouse` now asks
  only for `اسم المستودع`. The branch is the main branch (`isMain`, else the
  first) and the code is generated by `nextWarehouseCode` as the next free
  `WH-NN`. `isDefault` is sent as `false`; Arabic name and the default switch
  were removed from the dialog. Verified: `flutter analyze` clean (same one
  pre-existing info), `warehouses_screen_test` 2 passing.
- 2026-12-12 — Workforce (HR) module removed from the app UI: the `/employees`,
  `/attendance`, `/shifts` and `/payroll` routes, the sidebar section
  `secWorkforce`, the unused `navEmployees`/`navAttendance`/`navShifts`/
  `navPayroll` strings, and `features/admin/presentation/workforce_screen.dart`
  are gone; the dashboard cashier card now links to `/sales`. The backend
  `/employees` and `/attendance` APIs are unchanged. Verified: `flutter analyze`
  clean (the old `workforce_screen.dart` info is gone with the file),
  `admin_governance_screens_test` + `warehouses_screen_test` 4 passing.
- 2026-12-12 — Reports workspace added: backend `reports/` module serves
  `GET /reports/:type` and `/reports/:type/export` for eight families — sales,
  purchases, profit, inventory, customers, suppliers, expenses, summary — with
  `from`/`to`/`branchId` filters, KPI summaries, daily series, breakdowns and
  rows, all company-scoped and JWT-guarded. Dashboard lost its old two report
  routes to avoid a duplicate path. Flutter `ReportsScreen` has eight tabs, a
  today/7d/30d/90d/custom range filter, KPI cards, fl_chart trend line,
  breakdown bars, paginated tables and CSV export; the sidebar now has a
  `Reports` section with the eight sub-items (`/reports/sales` …
  `/reports/summary`). Verified: `tsc --noEmit`, `nest build`, Jest 13 suites /
  101 tests, `flutter analyze` clean, `flutter test` 44 passing,
  `flutter build web --release` and Drift files copied. All eight endpoints
  returned HTTP 200 with live data and CSV export returned 200.
- 2026-12-12 — Warehouses page can edit and delete: backend adds
  `PATCH /warehouses/:id` (`UpdateWarehouseDto`, `org.manage`) and
  `DELETE /warehouses/:id` (soft delete: `isActive=false`, `isDefault=false`,
  scoped to the company). Flutter adds an ACTIONS column on `/warehouses`
  (`warehouse-edit-<id>` / `warehouse-delete-<id>`), `showEditWarehouseDialog`
  + `EditWarehouseDialog` in `warehouse_form.dart` (name only, sends `name` and
  `nameAr`), and a danger confirm before delete. Verified: `nest build`,
  `flutter analyze` clean, `flutter build web --release` and the two Drift web
  files copied into `build/web`, `DELETE /warehouses/:id` returns 401 without a
  token (route mapped). Not clicked in a browser.
- 2026-12-12 — Google sign-in replaces Facebook/Twitter: `POST /auth/google`
  and `POST /auth/google/register` verify a Google ID token (`google-auth-library`,
  audience list from `GOOGLE_CLIENT_ID`), then reuse the normal session issuer
  (`AuthService.issueSessionForUser`). Login matches the user by email; register
  provisions a tenant with the Google name and email through `TenantsService`.
  Flutter adds `google_sign_in` + `google_sign_in_web`, `GoogleAuthService`, and
  `GoogleAuthButton` (official web button, native button on Android/iOS);
  `social_login_buttons.dart` and the Facebook/Twitter colours are deleted.
  The Google section hides when `GOOGLE_CLIENT_ID` is not set or on Windows.
  Verified: `tsc --noEmit`, `nest build`, Jest 13 suites / 101 tests,
  `flutter analyze` clean, `flutter test` 44 passing (login goldens updated).
  Real Google sign-in not run: needs a client ID. Steps in `GOOGLE_SIGN_IN.md`.
- 2026-12-12 — Google sign-in on the Windows EXE uses the system browser:
  `google_desktop_signin.dart` starts a loopback `HttpServer` on 127.0.0.1, opens
  the Google authorization page with `url_launcher`, checks `state`, verifies PKCE
  (S256), swaps the code at `oauth2.googleapis.com/token`, and returns the ID
  token. `GoogleAuthService` treats Windows as supported, feeds the token to the
  same `POST /auth/google` and `/auth/google/register` endpoints, and
  `GoogleAuthButton` shows a spinner while the browser is open. New build
  defines: `GOOGLE_DESKTOP_CLIENT_ID` and `GOOGLE_DESKTOP_CLIENT_SECRET` (the
  Desktop client ID must also be in the backend `GOOGLE_CLIENT_ID` list). New
  dependencies: `url_launcher`, `crypto`. Verified: `flutter analyze` clean,
  `flutter test` passing, `flutter build web --release` succeeded. The Windows
  EXE build is still blocked by the missing MSVC toolchain, so the desktop sign-in
  was not run.
- 2026-12-13 — Android Google client wired in and the release APK built: the
  Android client ID `1047697654798-o5kccgocierenol2bege5sot3tnn01r5` is now in
  the backend `GOOGLE_CLIENT_ID` list after the web ID. The app still takes only
  the web ID at build time, because the ID token audience stays the web client.
  Debug signing SHA-1 (also the SHA-1 inside `app-release.apk`) is
  `B1:80:21:68:FB:73:CC:C3:E1:E5:B2:25:A1:2A:4B:47:34:17:36:59`; the Google Cloud
  Android client must hold this value. `android/gradle.properties` now pins
  `org.gradle.java.home=C:/Program Files/Zulu/zulu-17` (the Android Gradle plugin
  needs Java 17), sets `kotlin.compiler.execution.strategy=in-process` because the
  Kotlin compile daemon could not start here, and lowers the heap to 4G. Toolchain
  added on this machine: Zulu JDK 17, NDK 27.0.12077973 (unpacked from the Google
  zip after `sdkmanager` stalled), CMake 3.22.1, Build-Tools 35, platforms 34-36.
  Verified: `flutter build apk --release --dart-define=GOOGLE_CLIENT_ID=<web id>`
  produced `build/app/outputs/flutter-apk/app-release.apk` (64.5 MB) and
  `apksigner verify --print-certs` shows that SHA-1. Android sign-in was not run
  on a device, and the app was not installed.
- 2026-12-13 — Phone UI: the Android window uses `LAYOUT_FULLSCREEN`, so the app
  draws under the notification bar. The portrait login and register pages now add
  `MediaQuery.paddingOf(context).top` to their scroll padding, so the teal header
  and the EN/عربي chip start below the system bar, and an
  `AnnotatedRegion<SystemUiOverlayStyle>` with `.dark` keeps the clock icons dark
  on the white strip. `flutter analyze` clean; the login page was checked on a
  Galaxy S10 (SM-G973U) over wireless ADB and the header is clear of the status
  bar. The register page got the same change but was not viewed on the phone.
  Device test notes: phone `adb` needed `adb connect 192.168.0.102:45679`
  (wireless debugging); the API is reached through
  `adb reverse tcp:3000 tcp:3000`, so the APK keeps the default
  `http://localhost:3000/api/v1`.
- 2026-12-13 — System bars respected in the shell: `_TopNavBar` now grows by
  `MediaQuery.paddingOf(context).top` and paints its own colour behind the
  status bar, so the 60px bar row and every page below it start under the
  notification icons. The mobile `NavigationBar` sits inside a `ColoredBox` of
  `colorScheme.surface` with the bottom system inset as padding, so the tabs stay
  above the Android navigation bar. `ChangePasswordScreen` body is wrapped in
  `SafeArea`. Colours, spacing and the 60px bar height are unchanged.
  Verified: `flutter analyze` clean, release APK built. On-device look at the
  dashboard was not done: the wireless ADB session dropped before install.
- 2026-12-13 — Stale release APK was the reason the shell inset looked missing.
  Gradle skipped the Flutter compile, so `libapp.so` stayed at 04:55 while
  `erp_shell.dart` was newer. `erp_shell.dart` now reads
  `MediaQuery.viewPaddingOf(context)` once in `ErpShell.build` (above the
  Scaffold, where no slot strips it) and passes the top inset into `_TopNavBar`;
  the mobile `NavigationBar` uses the same bottom inset. The full rebuild
  (after deleting `build/app/intermediates/flutter` and
  `.dart_tool/flutter_build`) produced a new `app.so` and APK at 06:11.
  Not installed yet: the phone stopped accepting wireless ADB.
