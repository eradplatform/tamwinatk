# Corporate Excel (.xlsx) Design Audit

Project: `H:\hitham\grocery system v1`  
Generator: [report_xlsx_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_xlsx_generator.dart)  
Primary Toolbar Button: **Export Excel (.xlsx)** in [report_actions.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/presentation/widgets/report_actions.dart)

## 1. Data Verification Finding
- Inspected PostgreSQL `grocery_system_db`: `SalesInvoice` contains `1` invoice (`2026-12-10 17:40:36.074`), `Product` contains `0` items.
- Newly registered test tenants or date ranges outside `2026-12-10` genuinely have `0` matching sales rows, so exports show a clean empty state rather than fabricating records.

## 2. Corporate Design & Excel Verification
- **Sales Workbook Sheets:** `Sales Summary` (`ملخص المبيعات`), `Sales Details` (`تفاصيل المبيعات`), and `Payment Summary` (`ملخص الدفع`).
- **Styling & Native Excel Features:** `#0F766E` teal header, `#F8FAFC` alternating rows, `#CBD5E1` thin borders, `#,##0.00` number formatting, frozen header rows, Excel AutoFilters, real `=SUM(...)` formulas, landscape print setup, and RTL (`rightToLeft="1"`) for Arabic.
- **Microsoft Excel COM Verification (`1_sales_ar.xlsx`):**
  - `sheets=[ملخص المبيعات,تفاصيل المبيعات,ملخص الدفع]`
  - `rows=7 cols=6`, `h1=[رقم الفاتورة]`, `sumFormula=[=SUM(F5:F6)]`, `sumVal=[11,500.00]`
  - Status: **PASS**
