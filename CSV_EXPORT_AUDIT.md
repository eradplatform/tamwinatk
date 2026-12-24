# CSV & Excel Export Audit

Project: `H:\hitham\grocery system v1`  
CSV Generator: [report_csv_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_csv_generator.dart)  
XLSX Generator: [report_xlsx_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_xlsx_generator.dart)

## Root Causes Diagnosed & Fixed
1. **CSV Single-Column Collapse & Corrupted Arabic in Excel:**
   - Windows regional setting on this system (`HKCU:\Control Panel\International`) is `ar-SA` with list separator `sList = ;`.
   - Including `sep=,` after a UTF-8 BOM (`0xEF 0xBB 0xBF`) caused Microsoft Excel to reject UTF-8 BOM detection (producing Windows-1252 mojibake) and ignore `,` (putting the entire line in cell A1).
   - **Fix:** Removed `sep=` and switched default Excel-compatible CSV delimiter to `;` with UTF-8 BOM (`0xEF 0xBB 0xBF`) and CRLF (`\r\n`) endings.
2. **XLSX ECMA-376 Tag Order (`<autoFilter>` vs `<mergeCells>`):**
   - Excel COM rejected `.xlsx` when `<mergeCells>` appeared before `<autoFilter>`. Reordered `<autoFilter>` before `<mergeCells>` + `<pageMargins>` before `<pageSetup>`.

## Real Microsoft Excel Verification Results

| Artifact | Format & Encoding | Excel COM Result | Arabic & Formulas | Status |
|---|---|---|---|---|
| `scratch/sample_csv/sales_ar.csv` | UTF-8 BOM (`EF BB BF`), `;`, CRLF | `rows=2 cols=8` | `h1=[رقم الفاتورة]`, `v3=[شركة "الأمل"؛ فرع 1]`, `v8=[1500.5]` | PASS |
| `scratch/sample_csv/sales_en.csv` | UTF-8 BOM (`EF BB BF`), `;`, CRLF | `rows=2 cols=8` | `h1=[Invoice No.]`, `v3=[Customer A]`, `v8=[100]` | PASS |
| `scratch/sample_xlsx/1_sales_ar.xlsx` | OpenXML `.xlsx` (3 sheets) | `sheets=[الملخص,التفاصيل,التفصيل]`, `rows=7 cols=6` | `h1=[رقم الفاتورة]`, `sumFormula=[=SUM(F5:F6)]`, `sumVal=[11,500.00]` | PASS |
