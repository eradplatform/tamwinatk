# Database ER Diagram & Complete PostgreSQL / Prisma Schema

## 1. Entity-Relationship Diagram

```mermaid
erDiagram
    Company ||--o{ Branch : has
    Branch ||--o{ Warehouse : has
    Branch ||--o{ CashRegister : has
    Company ||--o{ User : employs
    Role ||--o{ RolePermission : grants
    Permission ||--o{ RolePermission : assigned_to
    User }o--|| Role : has
    User ||--o{ EmployeeAttendance : logs

    Category ||--o{ Product : contains
    Unit ||--o{ Product : base_unit
    Product ||--o{ ProductUnitConversion : converts
    Product ||--o{ Barcode : identified_by
    Product ||--o{ Batch : tracked_in
    Warehouse ||--o{ StockBalance : holds
    Warehouse ||--o{ StockMovement : records
    Product ||--o{ StockMovement : moves

    Supplier ||--o{ PurchaseInvoice : supplies
    PurchaseInvoice ||--o{ PurchaseInvoiceItem : contains
    Supplier ||--o{ SupplierPayment : receives

    Customer ||--o{ SalesInvoice : buys
    SalesInvoice ||--o{ SalesInvoiceItem : contains
    SalesInvoice ||--o{ SalesPayment : paid_by
    CashRegister ||--o{ CashShift : opens
    CashShift ||--o{ SalesInvoice : processes

    Account ||--o{ JournalEntryLine : posts
    JournalEntry ||--o{ JournalEntryLine : balances
    Branch ||--o{ ExpenseIncome : records

    Company ||--o{ Device : registers
    Device ||--o{ SyncLog : syncs
    User ||--o{ AuditLog : triggers
```

---

## 2. Complete Prisma Schema (`schema.prisma`)

All primary keys use `UUID` (`@db.Uuid`), all monetary and quantity fields use `Decimal` (`@db.Decimal(18, 4)`), and financial/inventory ledgers are append-only (`deletedAt` is never used to hard-delete financial records).

```prisma
generator client {
  provider = "prisma-client-js"
}

datasource db {
  provider = "postgresql"
  url      = env("DATABASE_URL")
}

// ==========================================
// 1. ORGANIZATION & MULTI-TENANCY
// ==========================================

model Company {
  id          String   @id @default(uuid()) @db.Uuid
  name        String
  nameAr      String?
  taxNumber   String?
  currency    String   @default("USD")
  timezone    String   @default("UTC")
  logoUrl     String?
  isActive    Boolean  @default(true)
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt

  branches    Branch[]
  users       User[]
  products    Product[]
  categories  Category[]
  units       Unit[]
  suppliers   Supplier[]
  customers   Customer[]
  accounts    Account[]
  promotions  Promotion[]
  devices     Device[]
  settings    SystemSetting[]
}

model Branch {
  id          String   @id @default(uuid()) @db.Uuid
  companyId   String   @db.Uuid
  code        String
  name        String
  nameAr      String?
  address     String?
  phone       String?
  isMain      Boolean  @default(false)
  isActive    Boolean  @default(true)
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt

  company       Company        @relation(fields: [companyId], references: [id])
  warehouses    Warehouse[]
  cashRegisters CashRegister[]
  salesInvoices SalesInvoice[]
  purchases     PurchaseInvoice[]
  expenses      ExpenseIncome[]
  attendances   EmployeeAttendance[]

  @@unique([companyId, code])
}

model Warehouse {
  id          String   @id @default(uuid()) @db.Uuid
  branchId    String   @db.Uuid
  code        String
  name        String
  nameAr      String?
  isDefault   Boolean  @default(false)
  isActive    Boolean  @default(true)
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt

  branch         Branch          @relation(fields: [branchId], references: [id])
  stockBalances  StockBalance[]
  stockMovements StockMovement[]
  batches        Batch[]

  @@unique([branchId, code])
}

// ==========================================
// 2. AUTH, ROLES, PERMISSIONS & EMPLOYEES
// ==========================================

model Role {
  id          String   @id @default(uuid()) @db.Uuid
  companyId   String   @db.Uuid
  name        String
  description String?
  isSystem    Boolean  @default(false)
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt

  users       User[]
  permissions RolePermission[]

  @@unique([companyId, name])
}

model Permission {
  id          String   @id @default(uuid()) @db.Uuid
  code        String   @unique // e.g. "pos.checkout", "inventory.adjust"
  module      String
  description String?

  roles       RolePermission[]
}

model RolePermission {
  roleId       String @db.Uuid
  permissionId String @db.Uuid

  role       Role       @relation(fields: [roleId], references: [id], onDelete: Cascade)
  permission Permission @relation(fields: [permissionId], references: [id], onDelete: Cascade)

  @@id([roleId, permissionId])
}

model User {
  id           String   @id @default(uuid()) @db.Uuid
  companyId    String   @db.Uuid
  branchId     String?  @db.Uuid
  roleId       String   @db.Uuid
  username     String   @unique
  email        String?  @unique
  passwordHash String
  pinHash      String?  // Quick POS switch PIN
  fullName     String
  fullNameAr   String?
  phone        String?
  isActive     Boolean  @default(true)
  lastLoginAt  DateTime?
  createdAt    DateTime @default(now())
  updatedAt    DateTime @updatedAt

  company      Company              @relation(fields: [companyId], references: [id])
  role         Role                 @relation(fields: [roleId], references: [id])
  attendances  EmployeeAttendance[]
  cashShifts   CashShift[]
  auditLogs    AuditLog[]
  notifications Notification[]
}

model EmployeeAttendance {
  id          String    @id @default(uuid()) @db.Uuid
  userId      String    @db.Uuid
  branchId    String    @db.Uuid
  clockInAt   DateTime
  clockOutAt  DateTime?
  notes       String?
  createdAt   DateTime  @default(now())

  user   User   @relation(fields: [userId], references: [id])
  branch Branch @relation(fields: [branchId], references: [id])
}

// ==========================================
// 3. PRODUCTS, CATEGORIES, UNITS & BARCODES
// ==========================================

model Category {
  id          String   @id @default(uuid()) @db.Uuid
  companyId   String   @db.Uuid
  parentId    String?  @db.Uuid
  name        String
  nameAr      String?
  imageUrl    String?
  sortOrder   Int      @default(0)
  isActive    Boolean  @default(true)
  version     Int      @default(1)
  updatedAt   DateTime @updatedAt

  company     Company    @relation(fields: [companyId], references: [id])
  parent      Category?  @relation("CategoryTree", fields: [parentId], references: [id])
  children    Category[] @relation("CategoryTree")
  products    Product[]
}

model Unit {
  id          String   @id @default(uuid()) @db.Uuid
  companyId   String   @db.Uuid
  name        String   // e.g. "Piece", "Box", "Kg"
  nameAr      String?
  symbol      String   // e.g. "pcs", "box", "kg"
  isFractional Boolean @default(false)
  updatedAt   DateTime @updatedAt

  company     Company                 @relation(fields: [companyId], references: [id])
  products    Product[]
  conversions ProductUnitConversion[]
  barcodes    Barcode[]
}

model Product {
  id              String   @id @default(uuid()) @db.Uuid
  companyId       String   @db.Uuid
  categoryId      String?  @db.Uuid
  baseUnitId      String   @db.Uuid
  sku             String
  name            String
  nameAr          String?
  description     String?
  costPrice       Decimal  @db.Decimal(18, 4)
  salePrice       Decimal  @db.Decimal(18, 4)
  wholesalePrice  Decimal? @db.Decimal(18, 4)
  taxRate         Decimal  @default(0) @db.Decimal(5, 2)
  minStockLevel   Decimal  @default(0) @db.Decimal(18, 4)
  trackBatches    Boolean  @default(false)
  trackExpiry     Boolean  @default(false)
  isWeighable     Boolean  @default(false)
  isActive        Boolean  @default(true)
  imageUrl        String?
  version         Int      @default(1)
  createdAt       DateTime @default(now())
  updatedAt       DateTime @updatedAt

  company       Company                 @relation(fields: [companyId], references: [id])
  category      Category?               @relation(fields: [categoryId], references: [id])
  baseUnit      Unit                    @relation(fields: [baseUnitId], references: [id])
  conversions   ProductUnitConversion[]
  barcodes      Barcode[]
  batches       Batch[]
  stockBalances StockBalance[]
  stockMovements StockMovement[]
  salesItems    SalesInvoiceItem[]
  purchaseItems PurchaseInvoiceItem[]

  @@unique([companyId, sku])
}

model ProductUnitConversion {
  id               String  @id @default(uuid()) @db.Uuid
  productId        String  @db.Uuid
  unitId           String  @db.Uuid
  conversionFactor Decimal @db.Decimal(18, 4) // e.g., 1 Box = 12 Pieces
  salePrice        Decimal? @db.Decimal(18, 4)
  costPrice        Decimal? @db.Decimal(18, 4)

  product Product @relation(fields: [productId], references: [id], onDelete: Cascade)
  unit    Unit    @relation(fields: [unitId], references: [id])

  @@unique([productId, unitId])
}

model Barcode {
  id        String   @id @default(uuid()) @db.Uuid
  productId String   @db.Uuid
  unitId    String   @db.Uuid
  code      String
  isPrimary Boolean  @default(false)
  updatedAt DateTime @updatedAt

  product Product @relation(fields: [productId], references: [id], onDelete: Cascade)
  unit    Unit    @relation(fields: [unitId], references: [id])

  @@unique([code, productId])
  @@index([code])
}

// ==========================================
// 4. INVENTORY, BATCHES & STOCK MOVEMENTS
// ==========================================

model Batch {
  id          String    @id @default(uuid()) @db.Uuid
  productId   String    @db.Uuid
  warehouseId String    @db.Uuid
  batchNumber String
  expiryDate  DateTime?
  quantity    Decimal   @db.Decimal(18, 4)
  costPrice   Decimal   @db.Decimal(18, 4)
  createdAt   DateTime  @default(now())
  updatedAt   DateTime  @updatedAt

  product   Product   @relation(fields: [productId], references: [id])
  warehouse Warehouse @relation(fields: [warehouseId], references: [id])

  @@unique([productId, warehouseId, batchNumber])
  @@index([expiryDate])
}

model StockBalance {
  id          String   @id @default(uuid()) @db.Uuid
  warehouseId String   @db.Uuid
  productId   String   @db.Uuid
  quantity    Decimal  @db.Decimal(18, 4)
  updatedAt   DateTime @updatedAt

  warehouse Warehouse @relation(fields: [warehouseId], references: [id])
  product   Product   @relation(fields: [productId], references: [id])

  @@unique([warehouseId, productId])
}

enum StockMovementType {
  PURCHASE_IN
  PURCHASE_RETURN_OUT
  SALE_OUT
  SALE_RETURN_IN
  ADJUSTMENT_IN
  ADJUSTMENT_OUT
  TRANSFER_IN
  TRANSFER_OUT
  EXPIRED_WRITE_OFF
}

model StockMovement {
  id            String            @id @default(uuid()) @db.Uuid
  warehouseId   String            @db.Uuid
  productId     String            @db.Uuid
  batchId       String?           @db.Uuid
  type          StockMovementType
  quantityDelta Decimal           @db.Decimal(18, 4) // Positive or negative
  unitCost      Decimal           @db.Decimal(18, 4)
  referenceType String            // e.g. "SALES_INVOICE", "PURCHASE_INVOICE"
  referenceId   String            @db.Uuid
  notes         String?
  createdBy     String            @db.Uuid
  createdAt     DateTime          @default(now())

  warehouse Warehouse @relation(fields: [warehouseId], references: [id])
  product   Product   @relation(fields: [productId], references: [id])

  @@index([warehouseId, productId, createdAt])
}

// ==========================================
// 5. SUPPLIERS & PURCHASING
// ==========================================

model Supplier {
  id         String   @id @default(uuid()) @db.Uuid
  companyId  String   @db.Uuid
  code       String
  name       String
  nameAr     String?
  phone      String?
  email      String?
  taxNumber  String?
  address    String?
  balance    Decimal  @default(0) @db.Decimal(18, 4)
  isActive   Boolean  @default(true)
  updatedAt  DateTime @updatedAt

  company   Company           @relation(fields: [companyId], references: [id])
  purchases PurchaseInvoice[]
  payments  SupplierPayment[]

  @@unique([companyId, code])
}

enum InvoiceStatus {
  DRAFT
  POSTED
  PARTIAL
  PAID
  RETURNED
  CANCELLED
}

model PurchaseInvoice {
  id             String        @id @default(uuid()) @db.Uuid
  branchId       String        @db.Uuid
  warehouseId    String        @db.Uuid
  supplierId     String        @db.Uuid
  invoiceNumber  String        @unique
  isReturn       Boolean       @default(false)
  originalId     String?       @db.Uuid
  subtotal       Decimal       @db.Decimal(18, 4)
  discountAmount Decimal       @default(0) @db.Decimal(18, 4)
  taxAmount      Decimal       @default(0) @db.Decimal(18, 4)
  totalAmount    Decimal       @db.Decimal(18, 4)
  paidAmount     Decimal       @default(0) @db.Decimal(18, 4)
  status         InvoiceStatus @default(POSTED)
  notes          String?
  createdBy      String        @db.Uuid
  createdAt      DateTime      @default(now())

  branch   Branch                @relation(fields: [branchId], references: [id])
  supplier Supplier              @relation(fields: [supplierId], references: [id])
  items    PurchaseInvoiceItem[]
}

model PurchaseInvoiceItem {
  id                String    @id @default(uuid()) @db.Uuid
  purchaseInvoiceId String    @db.Uuid
  productId         String    @db.Uuid
  unitId            String    @db.Uuid
  batchNumber       String?
  expiryDate        DateTime?
  quantity          Decimal   @db.Decimal(18, 4)
  unitCost          Decimal   @db.Decimal(18, 4)
  taxAmount         Decimal   @default(0) @db.Decimal(18, 4)
  totalAmount       Decimal   @db.Decimal(18, 4)

  purchaseInvoice PurchaseInvoice @relation(fields: [purchaseInvoiceId], references: [id], onDelete: Cascade)
  product         Product         @relation(fields: [productId], references: [id])
}

model SupplierPayment {
  id            String   @id @default(uuid()) @db.Uuid
  supplierId    String   @db.Uuid
  branchId      String   @db.Uuid
  amount        Decimal  @db.Decimal(18, 4)
  paymentMethod String   // CASH, BANK_TRANSFER, CHEQUE
  referenceNo   String?
  notes         String?
  createdBy     String   @db.Uuid
  createdAt     DateTime @default(now())

  supplier Supplier @relation(fields: [supplierId], references: [id])
}

// ==========================================
// 6. CUSTOMERS, POS, SALES & CASH REGISTER
// ==========================================

model Customer {
  id           String   @id @default(uuid()) @db.Uuid
  companyId    String   @db.Uuid
  code         String
  name         String
  nameAr       String?
  phone        String?
  email        String?
  address      String?
  creditLimit  Decimal  @default(0) @db.Decimal(18, 4)
  balance      Decimal  @default(0) @db.Decimal(18, 4)
  loyaltyPoints Decimal @default(0) @db.Decimal(18, 2)
  isActive     Boolean  @default(true)
  version      Int      @default(1)
  updatedAt    DateTime @updatedAt

  company       Company        @relation(fields: [companyId], references: [id])
  salesInvoices SalesInvoice[]

  @@unique([companyId, code])
}

model CashRegister {
  id        String   @id @default(uuid()) @db.Uuid
  branchId  String   @db.Uuid
  name      String
  isActive  Boolean  @default(true)

  branch Branch      @relation(fields: [branchId], references: [id])
  shifts CashShift[]
}

model CashShift {
  id             String    @id @default(uuid()) @db.Uuid
  cashRegisterId String    @db.Uuid
  userId         String    @db.Uuid
  openingBalance Decimal   @db.Decimal(18, 4)
  closingBalance Decimal?  @db.Decimal(18, 4)
  expectedBalance Decimal? @db.Decimal(18, 4)
  variance       Decimal?  @db.Decimal(18, 4)
  openedAt       DateTime  @default(now())
  closedAt       DateTime?
  status         String    @default("OPEN") // OPEN, CLOSED
  notes          String?

  cashRegister  CashRegister   @relation(fields: [cashRegisterId], references: [id])
  user          User           @relation(fields: [userId], references: [id])
  salesInvoices SalesInvoice[]
}

model SalesInvoice {
  id             String        @id @default(uuid()) @db.Uuid
  branchId       String        @db.Uuid
  warehouseId    String        @db.Uuid
  cashShiftId    String?       @db.Uuid
  customerId     String?       @db.Uuid
  invoiceNumber  String        @unique
  isReturn       Boolean       @default(false)
  originalId     String?       @db.Uuid
  subtotal       Decimal       @db.Decimal(18, 4)
  discountAmount Decimal       @default(0) @db.Decimal(18, 4)
  taxAmount      Decimal       @default(0) @db.Decimal(18, 4)
  totalAmount    Decimal       @db.Decimal(18, 4)
  paidAmount     Decimal       @default(0) @db.Decimal(18, 4)
  status         InvoiceStatus @default(POSTED)
  isHeld         Boolean       @default(false)
  idempotencyKey String?       @unique
  deviceId       String?       @db.Uuid
  createdBy      String        @db.Uuid
  createdAt      DateTime      @default(now())

  branch    Branch             @relation(fields: [branchId], references: [id])
  cashShift CashShift?         @relation(fields: [cashShiftId], references: [id])
  customer  Customer?          @relation(fields: [customerId], references: [id])
  items     SalesInvoiceItem[]
  payments  SalesPayment[]
}

model SalesInvoiceItem {
  id             String  @id @default(uuid()) @db.Uuid
  salesInvoiceId String  @db.Uuid
  productId      String  @db.Uuid
  unitId         String  @db.Uuid
  batchId        String? @db.Uuid
  quantity       Decimal @db.Decimal(18, 4)
  unitPrice      Decimal @db.Decimal(18, 4)
  discountAmount Decimal @default(0) @db.Decimal(18, 4)
  taxAmount      Decimal @default(0) @db.Decimal(18, 4)
  totalAmount    Decimal @db.Decimal(18, 4)

  salesInvoice SalesInvoice @relation(fields: [salesInvoiceId], references: [id], onDelete: Cascade)
  product      Product      @relation(fields: [productId], references: [id])
}

model SalesPayment {
  id             String   @id @default(uuid()) @db.Uuid
  salesInvoiceId String   @db.Uuid
  method         String   // CASH, CARD, WALLET, CREDIT
  amount         Decimal  @db.Decimal(18, 4)
  referenceNo    String?
  createdAt      DateTime @default(now())

  salesInvoice SalesInvoice @relation(fields: [salesInvoiceId], references: [id], onDelete: Cascade)
}

// ==========================================
// 7. PROMOTIONS & DISCOUNTS
// ==========================================

model Promotion {
  id            String   @id @default(uuid()) @db.Uuid
  companyId     String   @db.Uuid
  name          String
  nameAr        String?
  type          String   // PERCENTAGE, FIXED_AMOUNT, BUY_X_GET_Y
  value         Decimal  @db.Decimal(18, 4)
  minPurchase   Decimal? @db.Decimal(18, 4)
  startsAt      DateTime
  endsAt        DateTime
  isActive      Boolean  @default(true)
  updatedAt     DateTime @updatedAt

  company Company @relation(fields: [companyId], references: [id])
}

// ==========================================
// 8. ACCOUNTING, EXPENSES & INCOME
// ==========================================

enum AccountType {
  ASSET
  LIABILITY
  EQUITY
  REVENUE
  EXPENSE
}

model Account {
  id        String      @id @default(uuid()) @db.Uuid
  companyId String      @db.Uuid
  parentId  String?     @db.Uuid
  code      String
  name      String
  nameAr    String?
  type      AccountType
  isSystem  Boolean     @default(false)

  company Company            @relation(fields: [companyId], references: [id])
  lines   JournalEntryLine[]

  @@unique([companyId, code])
}

model JournalEntry {
  id            String   @id @default(uuid()) @db.Uuid
  companyId     String   @db.Uuid
  branchId      String   @db.Uuid
  entryNumber   String   @unique
  referenceType String
  referenceId   String   @db.Uuid
  description   String
  entryDate     DateTime @default(now())
  createdBy     String   @db.Uuid
  createdAt     DateTime @default(now())

  lines JournalEntryLine[]
}

model JournalEntryLine {
  id             String  @id @default(uuid()) @db.Uuid
  journalEntryId String  @db.Uuid
  accountId      String  @db.Uuid
  debit          Decimal @default(0) @db.Decimal(18, 4)
  credit         Decimal @default(0) @db.Decimal(18, 4)
  notes          String?

  journalEntry JournalEntry @relation(fields: [journalEntryId], references: [id], onDelete: Cascade)
  account      Account      @relation(fields: [accountId], references: [id])
}

model ExpenseIncome {
  id          String   @id @default(uuid()) @db.Uuid
  branchId    String   @db.Uuid
  accountId   String   @db.Uuid
  type        String   // EXPENSE, INCOME
  amount      Decimal  @db.Decimal(18, 4)
  description String
  occurredAt  DateTime @default(now())
  createdBy   String   @db.Uuid

  branch Branch @relation(fields: [branchId], references: [id])
}

// ==========================================
// 9. SYNC, DEVICES, AUDIT, NOTIFICATIONS & SETTINGS
// ==========================================

model Device {
  id           String    @id @default(uuid()) @db.Uuid
  companyId    String    @db.Uuid
  branchId     String    @db.Uuid
  deviceName   String
  platform     String    // WINDOWS, ANDROID, IOS, WEB
  lastSyncAt   DateTime?
  isActive     Boolean   @default(true)
  registeredAt DateTime  @default(now())

  company  Company   @relation(fields: [companyId], references: [id])
  syncLogs SyncLog[]
}

model IdempotencyKey {
  key        String   @id
  response   Json
  createdAt  DateTime @default(now())
}

model SyncLog {
  id         String   @id @default(uuid()) @db.Uuid
  deviceId   String   @db.Uuid
  direction  String   // PUSH, PULL
  itemCount  Int
  status     String   // SUCCESS, PARTIAL, FAILED
  details    String?
  createdAt  DateTime @default(now())

  device Device @relation(fields: [deviceId], references: [id])
}

model AuditLog {
  id         String   @id @default(uuid()) @db.Uuid
  userId     String   @db.Uuid
  action     String
  entityType String
  entityId   String   @db.Uuid
  oldValues  Json?
  newValues  Json?
  ipAddress  String?
  createdAt  DateTime @default(now())

  user User @relation(fields: [userId], references: [id])

  @@index([entityType, entityId])
}

model Notification {
  id        String   @id @default(uuid()) @db.Uuid
  userId    String   @db.Uuid
  title     String
  body      String
  type      String   // LOW_STOCK, EXPIRY_ALERT, SYNC_CONFLICT, SYSTEM
  isRead    Boolean  @default(false)
  createdAt DateTime @default(now())

  user User @relation(fields: [userId], references: [id])
}

model SystemSetting {
  id        String @id @default(uuid()) @db.Uuid
  companyId String @db.Uuid
  key       String
  value     String

  company Company @relation(fields: [companyId], references: [id])

  @@unique([companyId, key])
}
```
