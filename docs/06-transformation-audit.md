# Universal Grocery ERP — Codebase Audit & Transformation Gap Analysis

## 1. Current UI & UX Audit
Inspection of the live Flutter Web interface (`apps/flutter_app`) identified the following concrete issues:
1. **Excessive Whitespace & Low Information Density**: `DashboardScreen` renders 5 oversized `220px` `Wrap` cards floating over an empty canvas with no analytics charts, no comparison deltas, and no operational tables.
2. **Flat Navigation Shell**: `AdaptiveScaffold` uses a basic Material `NavigationRail` with 8 flat items (`/dashboard`, `/pos`, `/products`, `/inventory`, `/purchasing`, `/accounting`, `/sync`, `/settings`), lacking grouped enterprise sections (`OVERVIEW`, `SALES`, `INVENTORY`, `PROCUREMENT`, `FINANCE`, `WORKFORCE`, `MANAGEMENT`, `SYSTEM`).
3. **Missing Top Bar Workspace Controls**: The AppBar lacks company/branch selectors, global search / command palette, quick actions (`+ Open POS`, `+ Add Product`, `+ New Purchase`, `+ Record Expense`), notification center popover, and user profile/sign-out menu.
4. **No Shared Design System**: Spacing, borders, cards, badges, tables, and state views are ad-hoc across feature files rather than centralized in reusable design tokens and UI primitives.
5. **Incomplete Localization**: Many screen titles, labels, and navigation destinations are hardcoded in English instead of reacting dynamically to `EN` / `AR` (`RTL`/`LTR`) switching.

## 2. Backend & Database Gap Analysis
Inspection of `apps/backend` and `prisma/schema.prisma` identified:
1. **Organization Endpoints Missing**: `Company`, `Branch`, and `Warehouse` exist in Prisma, but no `/companies/current`, `/branches`, or `/warehouses` REST endpoints are exposed yet.
2. **Dashboard Analytics Too Basic**: `GET /dashboard/summary` returns only 5 static counters (`dailyRevenue`, `dailyOrdersCount`, `totalProducts`, `expiringBatchesCount`, `openShiftsCount`) with no date range filtering, no previous-period percentage comparisons, no COGS/profit/margin breakdown, and no chart series.
3. **Future Phases (Phases 3–9)**:
   - Schema & module expansion for `Brand`, `PurchaseOrder`, `StockTransfer`, `Stocktake`, `Payroll`, `SubscriptionPlan`, `Tenant` + PostgreSQL RLS, Redis job queues, and Hybrid local/cloud sync mode.

## 3. Incremental Transformation Roadmap (Preserving Working Modules)
- **Phase 1**: Audit (`docs/06-transformation-audit.md`), `OrganizationModule` (`/companies/current`, `/branches`, `/warehouses`), unified `ErpTokens` & reusable `ErpCard`/`ErpBadge`/`ErpButton`/`ErpDataTable`/`ErpStateViews`, bilingual `ErpStrings`, and collapsible sectioned `ErpShell`.
- **Phase 2**: Real PostgreSQL-backed `GET /dashboard/analytics` endpoint (10 KPIs + period comparisons + revenue series + payment/cashier/product/category/inventory/financial/branch analytics) + `fl_chart` BI Dashboard redesign.
- **Phases 3–9**: Module-by-module upgrades for Products, Inventory, Purchasing, POS, Accounting, Multi-Tenant SaaS/RLS, Hybrid Sync, Responsive/RTL QA, and Production Deployment.
