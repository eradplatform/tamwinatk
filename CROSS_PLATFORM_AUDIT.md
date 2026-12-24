# Cross-Platform Compatibility & Feature Audit

Project: `H:\hitham\grocery system v1`  
Backend: `apps/grocery-backend` (`http://192.168.1.113:3100/api/v1`, PostgreSQL `grocery_system_db`)  
Android Package ID: `com.universalgrocery.erp`

| Feature | Web | Android | Windows | Test Evidence | Remaining Issue |
|---|---|---|---|---|---|
| Email Registration (`POST /tenants/register`) | PASS | NOT TESTED | NOT TESTED | Live API + `grocery_system_db` E2E (`qa_tester_1216`) + `flutter test` | Real Android/Windows UI run pending |
| Email Login / Logout / Refresh | PASS | NOT TESTED | NOT TESTED | Live API + `grocery_system_db` + backend restart persistence | Real Android/Windows UI run pending |
| Session Persistence Across Restart | PASS | NOT TESTED | NOT TESTED | `auth_session_storage_web.dart` + `auth_session_storage_io.dart` (`platform_abstractions_test.dart`) | Real Android/Windows restart test pending |
| Google Sign-Up & Sign-In | NOT TESTED | NOT TESTED | NOT TESTED | `GoogleAuthService` + `UserIdentity` (`sub` mapping) + invalid token `401` tested | Interactive Google consent on real device/browser pending |
| POS Catalog & Barcode Search | PASS | NOT TESTED | NOT TESTED | `pos_screen_test.dart` (`flutter test`) | Real Android/Windows device run pending |
| POS Camera & Barcode Scanner | PASS | NOT TESTED | NOT SUPPORTED | `barcode_scanner_dialog_web.dart` (Web), `barcode_scanner_dialog_io.dart` (`mobile_scanner` + `permission_handler` + `CAMERA` permission on Android; manual/USB HID on Windows) | Physical Android phone camera test pending (no device connected); Windows uses USB/manual fallback |
| POS Checkout & Receipt Printing | PASS | NOT TESTED | NOT TESTED | `receipt_printer_web.dart`, `receipt_printer_io.dart`, `platform_abstractions_test.dart` | Physical Android/Windows print test pending |
| Products & Categories CRUD | PASS | NOT TESTED | NOT TESTED | `catalog_screens_test.dart` + backend `products.service.spec.ts` | Real Android/Windows run pending |
| Inventory & Warehouses | PASS | NOT TESTED | NOT TESTED | `warehouses_screen_test.dart` + `stock_movements_screen_test.dart` + `inventory.service.spec.ts` | Real Android/Windows run pending |
| Purchasing & Suppliers | PASS | NOT TESTED | NOT TESTED | `erp_operations_screens_test.dart` + `purchasing.service.spec.ts` | Real Android/Windows run pending |
| Sales Invoices & Held Orders | PASS | NOT TESTED | NOT TESTED | `sales_invoices_screen_test.dart` + `sales.service.spec.ts` | Real Android/Windows run pending |
| Customers & Credit Ledger | PASS | NOT TESTED | NOT TESTED | `customers_form_test.dart` + `customers.service.spec.ts` | Real Android/Windows run pending |
| Accounting & Expenses | PASS | NOT TESTED | NOT TESTED | `erp_operations_screens_test.dart` + `accounting.service.spec.ts` | Real Android/Windows run pending |
| Dashboard & Reports | PASS | NOT TESTED | NOT TESTED | `dashboard.service.spec.ts` + `flutter analyze` | Real Android/Windows run pending |
| Settings, Users & Roles | PASS | NOT TESTED | NOT TESTED | `admin_governance_screens_test.dart` + `admin.service.spec.ts` | Real Android/Windows run pending |
| Offline Drift DB & Outbox Sync | PASS | NOT TESTED | NOT TESTED | `sync_engine_test.dart` + `erad_offline_sync_test.dart` + `sync.service.spec.ts` | Real Android airplane-mode & reconnect test pending |
