# PDF Language Detection Audit

Project: `H:\hitham\grocery system v1`  
Locale Resolver: `resolveActivePdfLocale` in [report_pdf_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_pdf_generator.dart)

| Scenario | Status | Evidence |
|---|---|---|
| Locale priority (`Settings -> App -> System -> Fallback 'ar'`) | PASS | `resolveActivePdfLocale` unit tested in `reporting_system_test.dart` |
| Arabic PDF (RTL layout, RTL column order, `tahoma.ttf` embedded) | PASS | `reporting_system_test.dart` (35-row multi-page Arabic PDF) |
| English PDF (LTR layout, English headers & formatting) | PASS | `reporting_system_test.dart` (Arabic vs English PDF byte comparison) |
| Mixed Arabic & English business data preserved | PASS | `reporting_system_test.dart` (`عميل رقم i / Customer i`) |
| Download PDF & Print Report share same localized generator | PASS | Both `_downloadPdf` and `_printReport` in `reports_screen.dart` call `ReportPdfGenerator.generate` |
| Web live browser PDF & print verification | NOT TESTED | Rebuilt Web (`build/web`), interactive browser click pending |
| Android physical device PDF & print verification | NOT TESTED | No Android device connected (`flutter devices`) |
| Windows desktop PDF & print verification | NOT TESTED | Desktop UI run pending |
