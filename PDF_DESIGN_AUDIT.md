# Corporate PDF Design Audit

Project: `H:\hitham\grocery system v1`  
Generator: [report_pdf_generator.dart](file:///h:/hitham/grocery%20system%20v1/apps/flutter_app/lib/features/reports/data/report_pdf_generator.dart)

## 1. Corporate Table-First Design
- **Header (Every Page):** Company name from `GET /settings` (`ReportCompanyProfile`), address, phone, email, Tax/VAT No. (rendered only when configured), Report Title, Date Period (`From → To`), Generation Timestamp, Currency, and teal corporate rule (`#0F766E`).
- **Compact Financial Summary Strip:** Sleek bordered horizontal strip above the main table (no oversized empty statistic cards).
- **Main Data Table:** Fine borders (`#CBD5E1`), repeating headers across pages, subtle alternating row shading (`#F8FAFC`), automatic Landscape A4 for wide tables (`>= 6` columns), Portrait A4 for narrower tables, automatic **TOTAL / الإجمالي** footer row, and **Breakdown Summary** table when available.
- **RTL/LTR & Arabic Shaping:** Embedded `assets/fonts/tahoma.ttf` + `tahomabd.ttf` with `pw.TextDirection.rtl` and reversed RTL column order for Arabic.

## 2. Generated Sample PDFs Verified

| Sample Report | Locale & Orientation | Status | Output Artifact |
|---|---|---|---|
| 1. Sales Report (Arabic) | `ar` / RTL / Landscape A4 (10 cols + breakdown) | PASS | `scratch/sample_pdfs/1_sales_ar.pdf` |
| 2. Sales Report (English) | `en` / LTR / Landscape A4 (10 cols) | PASS | `scratch/sample_pdfs/2_sales_en.pdf` |
| 3. Purchase Report | `ar` / RTL / Landscape A4 (6 cols) | PASS | `scratch/sample_pdfs/3_purchases.pdf` |
| 4. Inventory Report | `ar` / RTL / Landscape A4 (7 cols) | PASS | `scratch/sample_pdfs/4_inventory.pdf` |
| 5. Expenses Report | `ar` / RTL / Portrait A4 (5 cols) | PASS | `scratch/sample_pdfs/5_expenses.pdf` |
