# REST API Endpoint Specification

- **Base URL**: `/api/v1`
- **Documentation**: Swagger UI at `/api/docs` (OpenAPI 3.0 JSON at `/api/docs-json`)
- **Authentication**: Bearer JWT (`Authorization: Bearer <access_token>`) + Refresh Token rotation
- **Headers**:
  - `X-Company-Id`: Active company UUID
  - `X-Branch-Id`: Active branch UUID
  - `X-Device-Id`: Registered client device UUID
  - `Idempotency-Key`: UUIDv4 for mutating requests (required on POS & Sync)
- **Standard Pagination**: `?page=1&limit=25&search=...&sortBy=createdAt&sortOrder=desc`

## 1. Auth & Roles (`/auth`, `/roles`, `/permissions`)
| Method | Endpoint | Description |
|---|---|---|
| POST | `/auth/login` | Login with username/password, returns JWT + refresh token + permissions |
| POST | `/auth/pin-login` | Quick POS cashier switch via PIN |
| POST | `/auth/refresh` | Rotate refresh token |
| POST | `/auth/logout` | Revoke refresh token |
| GET | `/auth/me` | Current user profile, branch, and permissions |
| GET/POST | `/roles` | List / create roles |
| PATCH/DELETE | `/roles/:id` | Update role & assign permissions |
| GET | `/permissions` | List all system permissions |

## 2. Organization (`/companies`, `/branches`, `/warehouses`)
| Method | Endpoint | Description |
|---|---|---|
| GET/PATCH | `/companies/current` | Get / update active company profile |
| GET/POST | `/branches` | List / create branches |
| PATCH | `/branches/:id` | Update branch |
| GET/POST | `/warehouses` | List / create warehouses |
| PATCH | `/warehouses/:id` | Update warehouse |

## 3. Products, Categories, Units & Barcodes
| Method | Endpoint | Description |
|---|---|---|
| GET/POST | `/categories` | Tree / list / create categories |
| PATCH/DELETE | `/categories/:id` | Update / deactivate category |
| GET/POST | `/units` | List / create units of measure |
| GET/POST | `/products` | Paginated product catalog with filters |
| GET | `/products/lookup?barcode=...` | Fast barcode lookup (returns product + unit + price + stock) |
| POST/PATCH | `/products/:id` | Create / update product, unit conversions, and barcodes |
| POST | `/products/:id/barcodes` | Add barcode to product/unit |

## 4. Inventory, Stock Movements & Batches
| Method | Endpoint | Description |
|---|---|---|
| GET | `/inventory/balances` | Stock balances by warehouse/product |
| GET | `/inventory/movements` | Immutable stock movement ledger |
| POST | `/inventory/adjustments` | Create stock adjustment (IN/OUT) |
| POST | `/inventory/transfers` | Transfer stock between warehouses |
| GET | `/batches` | List batches with expiry filters (`expiringInDays`) |
| POST | `/batches/write-off` | Write off expired batch |

## 5. Purchasing & Suppliers
| Method | Endpoint | Description |
|---|---|---|
| GET/POST | `/suppliers` | List / create suppliers |
| PATCH | `/suppliers/:id` | Update supplier |
| GET/POST | `/purchases` | List / create purchase invoices |
| POST | `/purchases/:id/return` | Create purchase return |
| GET/POST | `/supplier-payments` | Record / list supplier payments |

## 6. POS, Sales, Customers & Cash Register
| Method | Endpoint | Description |
|---|---|---|
| GET/POST | `/customers` | List / create customers |
| GET | `/customers/:id/ledger` | Customer account statement & balance |
| GET/POST | `/cash-registers` | List / create cash registers |
| POST | `/cash-shifts/open` | Open cashier shift with opening balance |
| POST | `/cash-shifts/:id/close` | Close shift with counted balance & variance |
| GET | `/cash-shifts/current` | Get active shift for current user/register |
| GET/POST | `/sales` | List / create POS sale (supports split payments & held carts) |
| GET | `/sales/held` | List held POS transactions |
| POST | `/sales/:id/return` | Process full or partial sales return |

## 7. Promotions, Accounting & Expenses
| Method | Endpoint | Description |
|---|---|---|
| GET/POST | `/promotions` | List / create promotions & discounts |
| PATCH | `/promotions/:id` | Update / toggle promotion |
| GET/POST | `/accounts` | Chart of accounts |
| GET/POST | `/journal-entries` | List / post manual journal entries |
| GET | `/accounting/trial-balance` | Trial balance report |
| GET/POST | `/expenses-income` | Record / list expenses and other income |

## 8. Employees, Attendance, Dashboard & Reports
| Method | Endpoint | Description |
|---|---|---|
| GET/POST | `/employees` | List / create employees |
| POST | `/attendance/clock-in` | Employee clock-in |
| POST | `/attendance/clock-out` | Employee clock-out |
| GET | `/dashboard/summary` | KPIs: daily sales, profit, low stock, expiring batches |
| GET | `/reports/:type` | Sales, inventory, tax, profit & loss, cashier reports |
| GET | `/reports/:type/export` | Export report as CSV / PDF / XLSX |

## 9. Offline Sync, Audit, Notifications, Settings & Backup
| Method | Endpoint | Description |
|---|---|---|
| POST | `/devices/register` | Register client device (Windows/Android/iOS/Web) |
| POST | `/sync/push` | Push batch of offline outbox mutations (idempotent) |
| GET | `/sync/pull` | Pull incremental master data & stock deltas |
| GET | `/audit-logs` | Query immutable audit trail |
| GET/PATCH | `/notifications` | List / mark notifications as read |
| GET/PATCH | `/settings` | Get / update company system settings |
| POST | `/backups/create` | Trigger PostgreSQL backup |
| GET | `/backups` | List available backups |
| POST | `/backups/:id/restore` | Restore database from backup (SuperAdmin only) |
