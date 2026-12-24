# Print Feature Audit

Project: `H:\hitham\grocery system v1`  
Print Service: [report_print_service.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/core/hardware/pdf/report_print_service.dart) (`_web.dart` / `_io.dart` / `_stub.dart`)  
Toolbar Component: [report_actions.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/presentation/widgets/report_actions.dart)

## Root Cause Diagnosed
- On Flutter Web, `Printing.layoutPdf` (`printing_web.dart`) dynamically injects `pdfjsLib` from `https://unpkg.com/pdfjs-dist@3.2.146` before printing, which stalls/fails if `unpkg.com` is unreachable or slow and breaks synchronous user-gesture print flow.
- Fixed by creating `ReportPrintService` (`report_print_service_web.dart`), which renders the generated PDF Blob in a hidden `<iframe>` and calls `contentWindow.print()` directly on load with zero external CDN dependencies, while `report_print_service_io.dart` uses native `Printing.layoutPdf` on Android & Windows (with Android `sharePdf` fallback if print services are unavailable).

| Report | Print Button Callback | PDF Generation | Web Print Dialog | Android Print Workflow | Windows Print Workflow | Test Evidence |
|---|---|---|---|---|---|---|
| Sales Report (`sales`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Purchases Report (`purchases`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Profit & Loss (`profit`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Inventory Report (`inventory`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Customers Report (`customers`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Suppliers Report (`suppliers`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Expenses Report (`expenses`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
| Financial Summary (`summary`) | PASS | PASS | NOT TESTED | NOT TESTED | NOT TESTED | `reporting_system_test.dart`, `flutter analyze` |
