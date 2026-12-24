# Database Entity-Relationship Diagram — Universal Grocery ERP

This ERD captures the complete unified multi-tenant, multi-branch, multi-warehouse relational model across all domains.

## 1. Multi-Tenancy, Organization & Security ERD

```mermaid
erDiagram
    SubscriptionPlan ||--o{ TenantSubscription : "governs"
    Tenant ||--o{ TenantSubscription : "subscribes"
    Tenant ||--o{ Company : "owns"
    Tenant ||--o{ User : "scopes"
    Tenant ||--o{ Role : "defines"
    Tenant ||--o{ TenantMembership : "grants"
    User ||--o{ TenantMembership : "holds"
    Role ||--o{ TenantMembership : "assigns"
    Role ||--o{ RolePermission : "includes"
    Permission ||--o{ RolePermission : "mapped_to"
    User ||--o{ Session : "authenticates"
    User ||--o{ LoginActivity : "logs"
    User ||--o{ PasswordResetToken : "requests"
    Company ||--o{ Branch : "operates"
    Branch ||--o{ Warehouse : "contains"
    Branch ||--o{ EmployeeAttendance : "records"
    User ||--o{ EmployeeAttendance : "clocks"
```

## 2. Catalog, Units, Multi-Warehouse Inventory & Batches ERD

```mermaid
erDiagram
    Category ||--o{ Category : "parent_of"
    Category ||--o{ Product : "classifies"
    Brand ||--o{ Product : "brands"
    Unit ||--o{ Product : "base_unit"
    Product ||--o{ ProductUnitConversion : "converts"
    Unit ||--o{ ProductUnitConversion : "from_to_unit"
    Product ||--o{ Barcode : "identifies"
    Product ||--o{ Batch : "lot_tracks"
    Warehouse ||--o{ Batch : "stores"
    Warehouse ||--o{ StockBalance : "holds"
    Product ||--o{ StockBalance : "summarized_in"
    Warehouse ||--o{ StockMovement : "records"
    Product ||--o{ StockMovement : "ledger_for"
    Batch ||--o{ StockMovement : "affects_lot"
    Warehouse ||--o{ StockAdjustment : "adjusts"
    Product ||--o{ StockAdjustment : "adjusted_item"
    StockTransfer ||--o{ StockTransferItem : "contains"
    Warehouse ||--o{ StockTransfer : "source_destination"
    Stocktake ||--o{ StocktakeItem : "counts"
    Warehouse ||--o{ Stocktake : "audits"
```

## 3. Procurement, POS Sales, Customers & Loyalty ERD

```mermaid
erDiagram
    Supplier ||--o{ PurchaseOrder : "receives"
    PurchaseOrder ||--o{ PurchaseOrderItem : "lines"
    PurchaseOrder ||--o{ PurchaseInvoice : "fulfilled_by"
    Supplier ||--o{ PurchaseInvoice : "bills"
    PurchaseInvoice ||--o{ PurchaseInvoiceItem : "items"
    Supplier ||--o{ SupplierPayment : "settled_by"
    PurchaseInvoice ||--o{ PurchaseReturn : "returned_via"
    PurchaseReturn ||--o{ PurchaseReturnItem : "return_lines"

    Branch ||--o{ CashRegister : "equips"
    CashRegister ||--o{ CashShift : "opens"
    User ||--o{ CashShift : "operates"
    CustomerGroup ||--o{ Customer : "tiers"
    Customer ||--o{ CustomerTransaction : "ledger"
    Customer ||--o{ LoyaltyTransaction : "points"
    LoyaltyProgram ||--o{ LoyaltyTier : "defines"

    CashShift ||--o{ SalesInvoice : "collects"
    Customer ||--o{ SalesInvoice : "buys"
    SalesInvoice ||--o{ SalesInvoiceItem : "line_items"
    SalesInvoice ||--o{ SalesPayment : "paid_with"
    SalesInvoice ||--o{ SaleReturn : "refunds"
    SaleReturn ||--o{ SaleReturnItem : "returned_lines"
```

## 4. Accounting, Notifications, Sync & Governance ERD

```mermaid
erDiagram
    Account ||--o{ Account : "parent_account"
    Account ||--o{ JournalEntryLine : "posts_to"
    JournalEntry ||--o{ JournalEntryLine : "balanced_lines"
    AccountingPeriod ||--o{ JournalEntry : "constrains"
    ExpenseCategory ||--o{ Expense : "groups"
    Account ||--o{ Expense : "charges"
    Branch ||--o{ Device : "registers"
    Branch ||--o{ OutboxEvent : "emits"
    Branch ||--o{ InboxEvent : "receives"
    Tenant ||--o{ AuditLog : "trails"
    Tenant ||--o{ Notification : "alerts"
    Tenant ||--o{ BackupRecord : "snapshots"
    Tenant ||--o{ DeletedKey : "tombstones"
```
