# System Architecture, Module Dependencies & Offline Synchronization Design

## 1. System Architecture

Universal Grocery ERP is a single-codebase, multi-platform enterprise resource planning system built around **one shared domain model**, **one NestJS REST API**, and **one centralized PostgreSQL database**, with **local-first offline persistence** on every client platform (Windows, Android, iOS, Web, Tablets).

```mermaid
flowchart TB
    subgraph Clients["Client Applications (Single Flutter Codebase)"]
        WIN["Windows Desktop\n(Drift / SQLite)"]
        MOB["Android & iOS / Tablets\n(Drift / SQLite)"]
        WEB["Web (Desktop & Tablet)\n(Drift / IndexedDB)"]
    end

    subgraph Edge["Edge / Reverse Proxy"]
        NGINX["Nginx\n(TLS, Rate Limiting, Gzip, Static Web)"]
    end

    subgraph Backend["Backend Services (NestJS + TypeScript)"]
        API["REST API + Swagger/OpenAPI\n(JWT + RBAC + Idempotency)"]
        SYNC["Sync Engine\n(Delta Pull, Outbox Push, Conflict Resolver)"]
        JOBS["Background Jobs\n(Backups, Alerts, Reports)"]
    end

    subgraph Data["Data & Storage"]
        PG[("PostgreSQL 16\n(Prisma ORM, UUIDs, Decimal)")]
        FS["Object / Backup Storage\n(Receipts, Exports, pg_dump)"]
    end

    WIN <-->|HTTPS / JSON| NGINX
    MOB <-->|HTTPS / JSON| NGINX
    WEB <-->|HTTPS / JSON| NGINX
    NGINX <--> API
    API --> SYNC
    API --> JOBS
    API <--> PG
    SYNC <--> PG
    JOBS --> FS
```

### Architectural Principles
1. **Local-First for Essential Workflows**: POS checkout, product/barcode lookup, customer lookup, and cash register operations read from and write to local storage first. A sale is only considered successful once persisted locally.
2. **Platform-Agnostic Business Logic**: All calculations (totals, taxes, discounts, unit conversions, stock deltas, accounting journal entries) live in pure Dart domain/application layers, independent of UI and storage drivers.
3. **Immutable Financial & Inventory Ledgers**: Financial transactions and stock movements are append-only. Corrections are recorded via reversals, returns, or adjustment entries—never hard-deleted.
4. **Multi-Tenant Hierarchy**: Every operational record is scoped by `companyId`, `branchId`, and (where applicable) `warehouseId`.
5. **Hardware Abstraction**: Receipt printers (ESC/POS, USB, Bluetooth, Network, Web Print), barcode scanners (HID keyboard, camera, serial), and cash drawers are abstracted behind Dart interfaces with platform-specific adapters.

---

## 2. Module Dependency Map

All 24 business modules are organized into 5 architectural tiers. Dependencies flow strictly downward (or laterally within the same tier via domain events/interfaces).

```mermaid
flowchart TD
    T0["Tier 0: Platform & Core\nAuth, Roles & Permissions, System Settings, Audit Logs, Notifications"]
    T1["Tier 1: Organization & Master Data\nCompanies/Branches/Warehouses, Employees & Attendance, Units & Conversions, Products & Categories, Barcodes"]
    T2["Tier 2: Inventory & Partners\nInventory & Stock Movements, Batch & Expiration, Suppliers, Customers, Promotions & Discounts"]
    T3["Tier 3: Core Operations & Finance\nPOS & Checkout, Cash Register & Shifts, Sales & Returns, Purchasing & Returns, Supplier Payments, Customer Accounts, Expenses & Income, Accounting & GL"]
    T4["Tier 4: Intelligence, Sync & Ops\nDashboard & Analytics, Reports & Exports, Offline Synchronization, Backup & Restoration"]

    T4 --> T3
    T3 --> T2
    T2 --> T1
    T1 --> T0
    T3 --> T0
    T4 --> T0
```

### Module-by-Module Dependency Summary
| # | Module | Depends On |
|---|---|---|
| 1 | Dashboard & Analytics | Sales, Inventory, Purchasing, Accounting, Cash Register |
| 2 | POS & Checkout | Products, Barcodes, Units, Inventory, Batches, Promotions, Customers, Cash Register, Sync |
| 3 | Products & Categories | Units, Companies/Branches |
| 4 | Barcode Management | Products, Units |
| 5 | Units & Product Conversions | Core |
| 6 | Inventory & Stock Movements | Products, Units, Warehouses, Batches |
| 7 | Warehouses & Branches | Companies, Roles |
| 8 | Batch & Expiration Management | Products, Warehouses |
| 9 | Purchasing & Purchase Returns | Suppliers, Products, Units, Warehouses, Batches, Inventory, Accounting |
| 10 | Suppliers & Supplier Payments | Purchasing, Accounting, Cash Register |
| 11 | Customers & Customer Accounts | Sales, Accounting |
| 12 | Sales & Sales Returns | Products, Inventory, Customers, Promotions, Accounting |
| 13 | Accounting & Financial Management | Core (Chart of Accounts, Journal Entries) |
| 14 | Cash Register & Cashier Shifts | Branches, Employees, Sales, Expenses, Accounting |
| 15 | Expenses & Income | Accounting, Cash Register, Branches |
| 16 | Employees & Attendance | Branches, Roles & Permissions |
| 17 | Roles & Permissions | Auth |
| 18 | Promotions & Discounts | Products, Categories, Branches |
| 19 | Reports & Exports | All operational & financial modules |
| 20 | Notifications | Inventory (low stock), Batches (expiry), Sync, Auth |
| 21 | Audit Logs | Auth, All modules (event-driven) |
| 22 | System Settings | Companies, Branches |
| 23 | Backup & Restoration | Database, Object Storage, Roles |
| 24 | Offline Synchronization | Device Registration, Outbox Queue, All offline-capable modules |

---

## 3. Offline Synchronization Design

### 3.1 Storage Engines
- **Windows / Android / iOS**: `Drift` backed by `sqlite3` (native FFI).
- **Web**: `Drift` backed by `WasmDatabase` / `IndexedDB` (`drift/wasm.dart`), using the exact same Drift table definitions and DAOs.

### 3.2 Durable Outbox & Idempotency
Every offline mutation (e.g., POS sale, return, cash shift open/close, expense, stock adjustment) is written atomically in a **single local database transaction**:
1. Write the domain record(s) (e.g., `sales_invoices`, `sales_invoice_items`, `stock_movements`).
2. Append an entry to `sync_outbox` with:
   - `id`: UUIDv4 (client-generated)
   - `idempotencyKey`: UUIDv4 (unique per business operation)
   - `entityType`: e.g. `POS_SALE`, `CASH_SHIFT_CLOSE`
   - `entityId`: UUID of the aggregate root
   - `payload`: Canonical JSON snapshot
   - `status`: `PENDING` | `IN_FLIGHT` | `ACKED` | `CONFLICT` | `FAILED`
   - `retryCount`: integer
   - `nextRetryAt`: timestamp (exponential backoff with jitter: 5s, 15s, 45s, 2m, 5m, max 15m)
   - `createdAt`: client UTC timestamp

### 3.3 Push & Pull Protocol
- **Push (`POST /api/v1/sync/push`)**:
  - Client sends batches of up to 50 `PENDING` outbox items ordered by `createdAt`.
  - Server checks `idempotency_keys` table. If already processed, returns the cached `ACK` immediately without re-executing.
  - Otherwise, server validates, applies the mutation inside a PostgreSQL transaction, records the `idempotencyKey`, and returns `ACK` with `serverVersion` / `serverTimestamp`.
- **Pull (`GET /api/v1/sync/pull?deviceId=...&since=...`)**:
  - Client pulls incremental deltas (`updatedAt > lastSyncCursor`) for master data (products, barcodes, prices, promotions, customers, stock levels, permissions).
  - Cursor is updated only after local Drift transaction commits.

### 3.4 Conflict Detection & Resolution
- **Never silently overwrite stock quantities**:
  - Stock is **event-sourced via `stock_movements`** (deltas: `-qty`, `+qty`), not overwritten with absolute values.
  - If an offline sale causes warehouse stock to go negative on the server, the server accepts the sale (since the physical goods already left the store) and flags a `STOCK_NEGATIVE_CONFLICT` notification/alert for manager review and stock reconciliation.
- **Master Data (Products, Prices, Customers)**:
  - Server-wins by default using optimistic concurrency (`version` integer).
  - If a local draft edit conflicts with a newer server version, the outbox item is marked `CONFLICT`, surfaced in the **Sync Monitor** UI for manual resolution (Keep Server / Re-apply Local).

### 3.5 Sync Monitoring
- Dedicated **Sync Status** indicator in the app bar (Online / Offline / Syncing / Conflicts count).
- Dedicated **Offline Synchronization** module screen showing:
  - Pending outbox items, failed items, and conflict queue
  - Manual "Sync Now" trigger
  - Device registration details & last successful pull/push timestamps
