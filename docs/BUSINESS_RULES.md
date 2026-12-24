# Authoritative Business Rules & Financial Formulas

This specification consolidates all 14 data-integrity invariants and mathematical formulas derived from Muafa Store and extended for multi-tenant, multi-branch Universal Grocery ERP.

---

## 1. The 14 Non-Negotiable Integrity Rules

1. **Movement-Backed Stock Only**: Every stock quantity change (`PURCHASE_IN`, `SALE_OUT`, `SALE_RETURN_IN`, `PURCHASE_RETURN_OUT`, `ADJUSTMENT_IN`, `ADJUSTMENT_OUT`, `TRANSFER_IN`, `TRANSFER_OUT`, `OPENING`, `DAMAGE`, `EXPIRED`) MUST insert an immutable `StockMovement` row in the same database transaction that updates `StockBalance`.
2. **Server-Side Price Truth**: When posting a `SalesInvoice` online (or validating on sync), the server retrieves `sellingPrice`, `wholesalePrice`, and `taxRate` from the database rather than trusting client-submitted unit prices (with offline price-variance logging when local cached prices differ).
3. **Historical Cost Snapshots**: Every `SalesInvoiceItem` and `SalesReturnItem` persists the product's `costPrice` at transaction time so historical COGS and profit never drift when purchase costs change later.
4. **Atomic Serializable Sales**: POS checkout executes inside a single database transaction (`Serializable` or row-level `SELECT ... FOR UPDATE` lock on `StockBalance`) so concurrent cashiers cannot oversell shared warehouse stock.
5. **FEFO Batch Consumption**: For products with `trackBatches = true`, sales, decreases, and purchase returns deduct from active batches ordered by `expiryDate ASC, createdAt ASC` (First-Expired-First-Out).
6. **Sales Return Quantity Cap**: For any `salesInvoiceItemId`, `returnQty <= originalSoldQty - sum(previousReturnQty)`. Cancelled invoices cannot be returned.
7. **PO Over-Receipt Guard**: When receiving against a `PurchaseOrder`, `receiveQty <= poItem.quantity - poItem.receivedQty`.
8. **Purchase Return Quantity Cap**: For any `purchaseInvoice` and product, `returnQty <= purchasedQty - sum(previousPurchaseReturnQty)`.
9. **Transactional Credit Limit & Freeze Guard**: Credit sales and `DEBT` transactions check `!customer.balanceFrozen` and `(customer.balance + creditAmount <= customer.creditLimit)` (when `creditLimit > 0`) inside the transaction.
10. **Traceable Party Ledgers**: Every change to `Customer.balance` or `Supplier.balance` writes a corresponding `CustomerTransaction` (with `balanceAfter`) or `SupplierPayment`/invoice ledger row.
11. **Immutable Financial Documents**: Posted invoices, returns, payments, stock movements, and journal entries are never hard-deleted. Corrections use compensating documents (`cancelSale`, return invoices, or reversing journal entries).
12. **Mandatory Audit Logging**: Auth events, catalog changes, stock adjustments, sales, returns, procurement, settings updates, user/role edits, and backups write an `AuditLog` record (`userId`, `action`, `entityType`, `entityId`, `oldValues`, `newValues`, `ipAddress`).
13. **Idempotency & Resurrection Prevention**: Mutating requests carry a UUID `idempotencyKey` (`clientId`). Replays return cached results via `IdempotencyKey`; deliberately purged keys are recorded in `DeletedKey` tombstones so offline retries never resurrect deleted records.
14. **Fixed-Point Decimal Arithmetic**: All currency values (`Decimal(18, 4)` / `Decimal(14, 2)`), quantities (`Decimal(18, 4)`), and unit conversion factors (`Decimal(18, 6)`) use `Prisma.Decimal` (backend) and Dart `Decimal` (frontend) with `HALF_UP` rounding — never IEEE-754 floats.

---

## 2. Authoritative Financial & Unit Conversion Formulas

| Metric | Formula |
|---|---|
| **Line Net** | `round2(qty * unitPrice - lineDiscount)` |
| **Line Tax** | `round2(lineNet * (taxRate / 100))` |
| **Invoice Total** | `sum(lineNet + lineTax) - invoiceDiscount` |
| **Net Sales (Incl. Tax)** | `sum(postedSales.totalAmount) - sum(salesReturns.totalAmount)` |
| **Net Sales (Excl. Tax)** | `sum(postedSales.totalAmount - postedSales.taxAmount) - sum(salesReturns.totalAmount)` |
| **COGS (Net)** | `sum(saleItem.qty * saleItem.costSnapshot) - sum(returnItem.qty * returnItem.costSnapshot)` |
| **Gross Profit** | `Net Sales (Excl. Tax) - COGS (Net)` |
| **Gross Profit Margin (%)** | `(Gross Profit / Net Sales (Excl. Tax)) * 100` (0 when sales = 0) |
| **Net Profit** | `Gross Profit - sum(Operating Expenses)` |
| **Inventory Valuation** | `sum(stockBalance.quantity * product.costPrice)` |
| **Unit Conversion** | `baseQty = transactionQty * conversionFactor` (e.g., `2 cartons * 12 boxes * 24 pieces = 576 pieces`) |
| **Loyalty Accrual** | `earnedPoints = floor(invoiceTotal / loyaltyEarnPerSpent)` (when `enableLoyalty = true`) |
| **Loyalty Redemption** | `creditValue = redeemedPoints * loyaltyPointValue` |
