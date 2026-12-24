# Cross-Platform Testing Strategy & Development Milestones

## 1. Cross-Platform Testing Strategy

| Layer | Scope | Tools | Target Platforms |
|---|---|---|---|
| **Backend Unit** | Services, tax/discount/unit math, double-entry accounting rules | Jest | Node.js / Docker |
| **Backend Integration** | NestJS controllers + Prisma + real PostgreSQL container | Jest + Supertest + Testcontainers | Docker / CI |
| **Flutter Unit** | Domain entities, `Decimal` calculations, unit conversions, sync outbox state machine | `flutter test` | Dart VM |
| **Flutter Widget** | Responsive breakpoints (Mobile/Tablet/Desktop), RTL/LTR (`ar`/`en`), Light/Dark themes | `flutter test` | Headless |
| **Local DB & Sync** | Drift SQLite & Web IndexedDB CRUD, idempotency, conflict detection | `flutter test` + `drift` in-memory / wasm | Windows, Android, iOS, Web |
| **E2E / Platform Smoke** | Full POS sale offline -> reconnect -> server sync -> receipt -> stock deduction | `integration_test` / Playwright (Web) | Windows, Android, iOS, Web |

---

## 2. Development Milestones (Phase-by-Phase)

### Phase 1: Foundation, Infrastructure & Core Backend
- Monorepo setup (`apps/backend`, `apps/flutter_app`, `docker/`)
- Docker Compose (PostgreSQL 16, NestJS API, Nginx, pg_dump backup service)
- Complete Prisma schema & initial migrations + seed script (default company, branch, warehouse, admin role, permissions, chart of accounts)
- Auth (JWT + Refresh + PIN), RBAC guard, Audit Log interceptor, Swagger/OpenAPI setup

### Phase 2: Flutter Core Shell, Design System & Local-First Engine
- Flutter app scaffold with Riverpod, GoRouter, Material 3 (Light/Dark), `ar`/`en` l10n + RTL/LTR
- Drift database schema (mirroring offline-capable entities + `sync_outbox`) for SQLite (Desktop/Mobile) and IndexedDB (Web)
- Offline Sync Engine (outbox push, delta pull, exponential backoff, conflict queue)
- Reusable ERP components (`AdaptiveScaffold`, `ErpDataTable`, `AsyncStateView`, `SyncStatusBadge`)

### Phase 3: Master Data & Inventory Core
- Companies, Branches, Warehouses
- Units & Product Conversions, Categories, Products, Barcodes
- Inventory & Stock Movements, Batch & Expiration Management

### Phase 4: POS, Cash Register & Sales
- Cash Register & Cashier Shifts (open/close/variance)
- POS & Checkout (fast barcode scan, cart, promotions/discounts, split payments, credit sales, held transactions, offline selling, receipt printing adapters)
- Customers & Customer Accounts, Sales & Sales Returns

### Phase 5: Purchasing, Suppliers & Accounting
- Suppliers & Supplier Payments
- Purchasing & Purchase Returns
- Accounting & Financial Management (Chart of Accounts, Journal Entries, Trial Balance)
- Expenses & Income

### Phase 6: Intelligence, Administration & Operations
- Employees & Attendance, Roles & Permissions
- Promotions & Discounts
- Dashboard & Analytics, Reports & Exports (CSV/PDF/XLSX)
- Notifications, Audit Logs, System Settings, Backup & Restoration, Sync Monitor

### Phase 7: Cross-Platform Verification & Release Builds
- Automated test suite execution across backend & Flutter
- Production builds: Windows `.exe`, Android `.apk`/`.aab`, iOS build configuration, Web production bundle
- Docker production deployment verification
