# Reporting Feature Audit

Project: `H:\hitham\grocery system v1`  
Unified Screen: [reports_screen.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/presentation/reports_screen.dart)  
Backend API: `GET /api/v1/reports/:type` & `GET /api/v1/reports/:type/export` (`apps/grocery-backend/src/reports/`)

| Report | Date Filters | Backend Filtering | PDF Generation | PDF Saving | Printing | Web | Android | Windows | Test Evidence | Remaining Issues |
|---|---|---|---|---|---|---|---|---|---|---|
| Sales Report (`sales`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Purchases Report (`purchases`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Profit & Loss (`profit`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Inventory Report (`inventory`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Customers Report (`customers`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Suppliers Report (`suppliers`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Expenses Report (`expenses`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
| Financial Summary (`summary`) | PASS | PASS | PASS | PASS | PASS | PASS | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter test`, `reports.service.ts` | Physical Android/Windows print dialog test pending |
