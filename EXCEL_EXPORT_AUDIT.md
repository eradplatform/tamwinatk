# Excel (.xlsx) Export Audit

Project: `H:\hitham\grocery system v1`  
Generator: [report_xlsx_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_xlsx_generator.dart)  
Toolbar: [report_actions.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/presentation/widgets/report_actions.dart) (4 visible actions: **Download PDF**, **Export Excel (.xlsx)**, **Export CSV**, **Print Report**)

## Features Implemented
- **Multi-Sheet Workbooks:** `Summary` / `الملخص`, `Details` / `التفاصيل`, and `Breakdown` / `التفصيل` (when breakdown data exists).
- **Corporate Styling:** Company name, contact & tax info, `#0F766E` bold white headers, `#F8FAFC` alternating row shading, thin `#CBD5E1` borders, `#,##0.00` numeric formatting, auto-fitted column widths, landscape print setup.
- **Excel Native Features:** Frozen header rows (`state="frozen"`), Excel AutoFilters (`<autoFilter>`), real `SUM(...)` formulas on Totals rows, and worksheet `rightToLeft="1"` for Arabic (`0` for English).

## Generated Sample Workbooks Verified

| Sample Workbook | Sheets | Features Verified (ZipDecoder + XML) | Status |
|---|---|---|---|
| `scratch/sample_xlsx/1_sales_ar.xlsx` | 3 (`الملخص`, `التفاصيل`, `التفصيل`) | `rightToLeft="1"`, frozen header, AutoFilter, `SUM(...)` | PASS |
| `scratch/sample_xlsx/2_sales_en.xlsx` | 2 (`Summary`, `Details`) | `rightToLeft="0"`, frozen header, AutoFilter, `SUM(...)` | PASS |
| `scratch/sample_xlsx/3_purchases.xlsx` | 2 (`الملخص`, `التفاصيل`) | `rightToLeft="1"`, frozen header, AutoFilter, `SUM(...)` | PASS |
| `scratch/sample_xlsx/4_inventory.xlsx` | 2 (`الملخص`, `التفاصيل`) | `rightToLeft="1"`, frozen header, AutoFilter, `SUM(...)` | PASS |
| `scratch/sample_xlsx/5_expenses.xlsx` | 2 (`الملخص`, `التفاصيل`) | `rightToLeft="1"`, frozen header, AutoFilter, `SUM(...)` | PASS |
