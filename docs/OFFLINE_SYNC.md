# Offline-First & Hybrid Cloud-Local Sync Architecture — Universal Grocery ERP

## 1. Deployment Topologies

Universal Grocery ERP supports three seamless runtime architectures built on one shared API and domain contract:

1. **Pure Cloud Mode**: Flutter POS/ERP clients connect directly to the Cloud NestJS + PostgreSQL cluster. Local **Drift** (`SQLite` on Windows/Android/macOS, `IndexedDB` via `drift/wasm` or `idb` on Flutter Web) stores catalog, customers, and pending offline transactions so cashiers keep selling during internet drops.
2. **Pure Local Branch Mode**: A supermarket branch runs Dockerized `NestJS + PostgreSQL + Redis` on local hardware (LAN server). All terminals sync to the branch server with sub-5ms LAN latency.
3. **Hybrid Cloud + Branch Server Mode (Multi-Branch Enterprise)**: Each branch runs its own local `NestJS + PostgreSQL` node for 100% LAN uptime, while a **Sync Worker** replicates operational deltas upstream to the Cloud Hub and pulls master catalog, pricing, user permissions, and inter-branch transfer orders downstream.

---

## 2. Client-Side Offline POS (`Drift` / `SQLite` / `IndexedDB`)

Adapted and expanded from Muafa Store's `src/shared/offline/outbox.ts`:

### Local Cached Read Models
- Products, multilingual names, barcodes, prices, taxes, unit conversions.
- Active FEFO batches and current branch warehouse stock snapshot.
- Customers (active status, credit limit, current cached balance, `balanceFrozen`).
- Active user permissions & cash shift metadata.

### Local Offline Outbox Queue
When network connectivity to the active server is lost (detected via health probe / request timeout):
- **Allowed Offline Operations**:
  - Creating completed POS sales (`SALE`) using UUIDv4 `clientId`.
  - Recording customer cash/card payments (`CUSTOMER_TXN`) using UUIDv4 `clientId`.
  - Opening/recording local cash shift events (reconciled upon reconnect).
- **Guardrails**:
  - Offline sale validates local cached stock (configurable allow-negative-offline policy per store vs strict block) and enforces cached customer credit limit & `balanceFrozen`.
  - Each queued item records `clientId`, `entityType`, `payloadJson`, `attemptCount`, `lastErrorCode`, `status` (`PENDING`, `SYNCING`, `FAILED_PERMANENT`, `SYNCED`), and exponential retry timestamp.

### Permanent Error & Tombstone Semantics
Exactly preserving and extending Muafa Store's replay rules:
- **Permanent Error Codes** (moved to **Failed Sync Queue** for manager review, never infinitely retried):
  - `INVALID_PRODUCT`, `INSUFFICIENT_STOCK`, `CREDIT_LIMIT_EXCEEDED`, `BALANCE_FROZEN`, `VALIDATION_ERROR`, `DELETED_KEY`, `SHIFT_CLOSED`
- **Idempotency Replay**:
  - Server checks `IdempotencyKey(tenantId, clientId)`. If already committed within active window, returns original `200` invoice/transaction cleanly and marks local outbox item `SYNCED`.
- **Tombstone (`DeletedKey`)**:
  - If an entity or key was explicitly voided/deleted on the server, `DeletedKey` prevents an offline retry from resurrecting deleted data and returns `DELETED_KEY`.
- **6-Hour Duplicate Submission Window**:
  - Re-submissions matching an identical customer transaction or payment signature within 6 hours return deduplication metadata rather than double-charging or double-crediting.

---

## 3. Hybrid Branch <-> Cloud Synchronization Protocol

### Outbox / Inbox Relational Tables
Every authoritative mutation on a Branch Local Server (or Cloud Hub) writes both the domain state and an **`OutboxEvent`** row inside the same ACID PostgreSQL transaction:

- **`OutboxEvent`**:
  - `id` (UUIDv7 ordered), `tenantId`, `companyId`, `branchId`, `sourceNodeId`
  - `aggregateType` (`PRODUCT`, `PRICE`, `SALE`, `PURCHASE`, `STOCK_MOVEMENT`, `CUSTOMER`, `CUSTOMER_TXN`, `TRANSFER`, `USER`, `JOURNAL_ENTRY`)
  - `aggregateId`, `eventType`, `version`, `payloadJson`
  - `status` (`PENDING`, `SENT`, `ACKED`, `CONFLICT`), `retryCount`, `nextRetryAt`, `createdAt`

- **`InboxEvent`**:
  - `id` (mirrors upstream `OutboxEvent.id`), `tenantId`, `sourceNodeId`, `processedAt`, `resultStatus` (`APPLIED`, `DUPLICATE_IGNORED`, `CONFLICT`)
  - Guarantees **exactly-once effect** even under at-least-once HTTP/queue delivery.

### Ownership & Directional Data Flow
| Entity Category | Authoritative Owner | Sync Direction |
| :--- | :--- | :--- |
| Tenant, Plan, Users, Roles, Chart of Accounts | Cloud Hub (or Master Node) | Cloud -> All Branches |
| Master Catalog (`Product`, `Category`, `Brand`, `UnitConversion`, `Barcode`) | Cloud Hub | Cloud -> All Branches (branch-level price overrides supported optionally) |
| Branch POS Sales, Cash Shifts, Local Receiving, Stocktakes | Originating Branch | Branch -> Cloud Hub (for consolidated BI & GL rollup) |
| Inter-Branch `StockTransfer` | Source Branch (dispatch) -> Cloud Hub -> Destination Branch (receipt) | Bidirectional state transitions |
| Customer Master & Credit Balance | Cloud Hub (authoritative credit balance) + Branch delta events | Bidirectional append-only `CustomerTransaction` events |

---

## 4. Conflict Resolution Policy (No Blind Last-Write-Wins on Inventory or Money)

| Data Type | Conflict Scenario | Resolution Strategy |
| :--- | :--- | :--- |
| **Inventory Quantities & Batches** | Concurrent sales on two offline terminals reduce the same batch below zero | **Append-Only Movement Delta**: Server applies each valid `StockMovement` delta chronologically rather than overwriting balances. If physical stock becomes negative, the server flags a `SyncConflict(INSUFFICIENT_STOCK)` notification for manager stocktake reconciliation rather than silently dropping a real receipt. |
| **Financial Ledger / Customer Balance** | Offline customer charge exceeds credit limit updated centrally | **Ledger Re-evaluation**: `CustomerTransaction` events are replayed serially under `Serializable` isolation. Payments (`PAYMENT`) always apply; credit charges (`CHARGE`) exceeding updated limits raise `CREDIT_LIMIT_EXCEEDED` into the manual resolution queue. |
| **Catalog & Prices** | Cloud admin updates price while branch edits description | **Field-Level Versioning / Hub Authority**: Master catalog price/tax changes from Cloud Hub win deterministically (`version` check); sales already completed offline retain their historical snapshot price. |
| **Deleted Records** | Offline update arrives for an invoice/record voided on server | **Tombstone Wins (`DeletedKey`)**: Mutation rejected with `DELETED_KEY` and surfaced in Sync Center. |

---

## 5. Sync Observability & Resilience UI

Top bar & System Sync screen expose:
- **Live Connectivity State**: `Online (Cloud Connected)` / `Local LAN Only` / `Offline (Queueing Locally)`.
- **Pending / Failed Counters**: Live badge count of local outbox items + branch-to-cloud backlog age.
- **Sync Conflict Center**: Side-by-side comparison allowing authorized `MANAGER` / `ADMINISTRATOR` users to **Retry**, **Accept Server State**, **Post Stock Variance Adjustment**, or **Discard Deleted Key**.
