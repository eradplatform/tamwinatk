# Flutter Folder Architecture & Cross-Platform Design

## 1. Repository & Flutter Folder Structure

The project uses a clean, feature-first + layered architecture inside `apps/flutter_app/` (and `apps/backend/` for NestJS):

```text
apps/flutter_app/
├── lib/
│   ├── main.dart
│   ├── app.dart                         # MaterialApp.router, Theme, Localization (AR/EN), RTL/LTR
│   ├── core/
│   │   ├── config/                      # Env, API base URL, build flavor
│   │   ├── constants/                   # App-wide constants, permission keys
│   │   ├── database/                    # Drift database, tables, DAOs, platform connection (sqlite3 vs wasm/IndexedDB)
│   │   ├── network/                     # Dio client, JWT interceptor, Idempotency-Key interceptor
│   │   ├── router/                      # GoRouter configuration, auth & permission guards
│   │   ├── sync/                        # Outbox processor, delta puller, conflict resolver, connectivity listener
│   │   ├── theme/                       # Material 3 light/dark themes, typography (Cairo/Inter), spacing tokens
│   │   ├── l10n/                        # ARB files (app_en.arb, app_ar.arb)
│   │   ├── hardware/                    # Abstract interfaces + platform adapters
│   │   │   ├── printer/                 # ReceiptPrinter (ESC/POS USB/TCP/BT, Web Print)
│   │   │   ├── scanner/                 # BarcodeScanner (HID keyboard, Mobile Camera)
│   │   │   └── cash_drawer/             # CashDrawer (ESC/POS kick)
│   │   └── widgets/                     # Reusable ERP components
│   │       ├── adaptive_scaffold.dart   # Desktop rail, Tablet rail, Mobile bottom/drawer, Web responsive
│   │       ├── erp_data_table.dart      # Paginated, filterable, sortable table
│   │       ├── async_state_view.dart    # Loading, error, empty states
│   │       └── sync_status_badge.dart   # Live online/offline/pending indicator
│   └── features/                        # 24 Business Modules (each with domain, data, presentation)
│       ├── auth/
│       ├── dashboard/
│       ├── pos/
│       ├── products/
│       ├── barcodes/
│       ├── units/
│       ├── inventory/
│       ├── warehouses/
│       ├── batches/
│       ├── purchasing/
│       ├── suppliers/
│       ├── customers/
│       ├── sales/
│       ├── accounting/
│       ├── cash_register/
│       ├── expenses_income/
│       ├── employees/
│       ├── roles_permissions/
│       ├── promotions/
│       ├── reports/
│       ├── notifications/
│       ├── audit_logs/
│       ├── settings/
│       ├── backup/
│       └── sync_monitor/
└── test/
    ├── unit/                            # Pure Dart domain & calculation tests
    ├── widget/                          # Responsive layout, RTL/LTR, POS UI tests
    └── integration/                     # End-to-end Drift + Sync + API tests
```

## 2. Feature Module Internal Structure
Every module in `lib/features/<module>/` follows:
- `domain/`: Pure Dart entities, value objects (e.g., `Decimal` money/quantity), repository interfaces, and business use-cases (zero Flutter/UI imports).
- `data/`: Drift DAOs, REST API data sources, and repository implementations (local-first read/write + outbox enqueue).
- `presentation/`: Riverpod `AsyncNotifier` / `Notifier` providers, screens, and responsive widgets.

## 3. Adaptive Layout Breakpoints
- **Mobile (`< 600px`)**: Bottom navigation / drawer, stacked cards, full-screen POS cart sheet.
- **Tablet (`600px - 1024px`)**: Compact `NavigationRail`, 2-column POS (catalog grid + cart).
- **Desktop & Web (`>= 1024px`)**: Expandable `NavigationRail` / sidebar, 3-pane POS (categories + product grid + cart/payment), keyboard shortcuts (`F1`–`F12`, `Enter` to pay, `Esc` to cancel).
