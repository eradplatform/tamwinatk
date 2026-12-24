export interface PermissionDefinition {
  code: string;
  module: string;
  description: string;
}

export interface RoleDefinition {
  code: string;
  name: string;
  description: string;
  permissions: string[];
}

export interface PlanDefinition {
  code: string;
  name: string;
  nameAr: string;
  maxCompanies: number;
  maxBranches: number;
  maxWarehouses: number;
  maxUsers: number;
  maxPosDevices: number;
  monthlyPrice: string;
  annualPrice: string;
  featuresJson: Record<string, boolean>;
}

/**
 * Complete RBAC permission taxonomy combining legacy Universal Grocery ERP codes
 * and full Muafa Store + Enterprise permissions.
 */
export const PERMISSION_CATALOG: PermissionDefinition[] = [
  { code: '*', module: 'system', description: 'Wildcard full tenant super-admin access' },
  { code: 'dashboard.view', module: 'dashboard', description: 'View analytics dashboard' },
  // Legacy + Granular POS & Sales
  { code: 'pos.checkout', module: 'pos', description: 'Process POS sales' },
  { code: 'pos.sell', module: 'pos', description: 'Sell at POS terminals' },
  { code: 'pos.return', module: 'pos', description: 'Process POS returns' },
  { code: 'sales.view', module: 'sales', description: 'View sales invoices' },
  { code: 'sales.cancel', module: 'sales', description: 'Void/cancel sales invoices' },
  { code: 'sales.return', module: 'sales', description: 'Process sales returns' },
  { code: 'cash.view', module: 'cash', description: 'View cash registers and shifts' },
  { code: 'cash.manage', module: 'cash', description: 'Manage cash registers and reconcile shifts' },
  // Catalog & Products
  { code: 'products.read', module: 'products', description: 'View products (legacy)' },
  { code: 'products.write', module: 'products', description: 'Create/edit products (legacy)' },
  { code: 'products.view', module: 'products', description: 'View products, categories, brands, units' },
  { code: 'products.manage', module: 'products', description: 'Manage products, categories, brands, units' },
  { code: 'products.import', module: 'products', description: 'Bulk import products' },
  { code: 'products.export', module: 'products', description: 'Export product catalog' },
  // Inventory & Warehousing
  { code: 'inventory.read', module: 'inventory', description: 'View inventory (legacy)' },
  { code: 'inventory.view', module: 'inventory', description: 'View stock balances, batches, and movements' },
  { code: 'inventory.adjust', module: 'inventory', description: 'Adjust stock' },
  { code: 'inventory.transfer', module: 'inventory', description: 'Create and receive stock transfers' },
  { code: 'inventory.stocktake', module: 'inventory', description: 'Execute physical stocktakes' },
  // Procurement & Suppliers
  { code: 'purchasing.write', module: 'purchasing', description: 'Create purchases (legacy)' },
  { code: 'suppliers.view', module: 'suppliers', description: 'View suppliers directory' },
  { code: 'suppliers.manage', module: 'suppliers', description: 'Create and edit suppliers' },
  { code: 'purchases.view', module: 'purchasing', description: 'View purchase orders and invoices' },
  { code: 'purchases.manage', module: 'purchasing', description: 'Create and approve purchase orders' },
  { code: 'purchases.receive', module: 'purchasing', description: 'Receive goods into warehouse' },
  { code: 'purchases.pay', module: 'purchasing', description: 'Record supplier payments' },
  { code: 'purchases.return', module: 'purchasing', description: 'Process purchase returns' },
  // Customers & Loyalty
  { code: 'customers.view', module: 'customers', description: 'View customer profiles and statements' },
  { code: 'customers.manage', module: 'customers', description: 'Manage customer accounts and credit limits' },
  { code: 'customers.collect', module: 'customers', description: 'Record customer debt payments' },
  { code: 'loyalty.manage', module: 'loyalty', description: 'Manage loyalty programs and points' },
  // Accounting, Expenses & Reports
  { code: 'accounting.read', module: 'accounting', description: 'View accounting (legacy)' },
  { code: 'accounting.write', module: 'accounting', description: 'Post journal entries (legacy)' },
  { code: 'accounting.view', module: 'accounting', description: 'View Chart of Accounts and ledgers' },
  { code: 'accounting.manage', module: 'accounting', description: 'Manage Chart of Accounts' },
  { code: 'accounting.journal', module: 'accounting', description: 'Create double-entry journal entries' },
  { code: 'accounting.close', module: 'accounting', description: 'Close accounting periods' },
  { code: 'expenses.manage', module: 'accounting', description: 'Record and categorize expenses' },
  { code: 'accounting.reports', module: 'accounting', description: 'View financial statements' },
  { code: 'reports.view', module: 'reports', description: 'View operational BI reports' },
  { code: 'reports.export', module: 'reports', description: 'Export reports to PDF/Excel/CSV' },
  // Workforce, RBAC & Organization
  { code: 'users.view', module: 'users', description: 'View employees and login activity' },
  { code: 'users.manage', module: 'users', description: 'Create, suspend, unlock, and reset users' },
  { code: 'roles.view', module: 'roles', description: 'View RBAC roles and permissions' },
  { code: 'roles.manage', module: 'roles', description: 'Manage roles & permissions' },
  { code: 'org.view', module: 'organization', description: 'View companies, branches, and warehouses' },
  { code: 'org.manage', module: 'organization', description: 'Manage branches and warehouses' },
  { code: 'attendance.view', module: 'workforce', description: 'View employee attendance records' },
  { code: 'attendance.manage', module: 'workforce', description: 'Clock in/out and manage attendance' },
  // Governance, Sync & Backups
  { code: 'audit.view', module: 'audit', description: 'View immutable audit logs' },
  { code: 'settings.manage', module: 'settings', description: 'Manage store, tax, and subscription settings' },
  { code: 'backups.manage', module: 'backups', description: 'Create & restore backups' },
  { code: 'sync.access', module: 'sync', description: 'Push offline sync batches and pull deltas' },
  { code: 'sync.manage', module: 'sync', description: 'Resolve sync conflicts and manage devices' },
];

const ALL_NON_WILDCARD = PERMISSION_CATALOG.filter((p) => p.code !== '*').map((p) => p.code);

/**
 * 8 baseline roles aligned with docs/MULTI_TENANCY.md and Muafa Store.
 */
export const BASELINE_ROLES: RoleDefinition[] = [
  {
    code: 'SUPER_ADMIN',
    name: 'SuperAdmin',
    description: 'Full tenant super administrator with wildcard access',
    permissions: ['*', ...ALL_NON_WILDCARD],
  },
  {
    code: 'BUSINESS_OWNER',
    name: 'Business Owner',
    description: 'Multi-company executive access across all branches, financials, and subscriptions',
    permissions: ALL_NON_WILDCARD.filter((c) => c !== 'backups.manage'),
  },
  {
    code: 'ADMINISTRATOR',
    name: 'Administrator',
    description: 'Full administrative and operational control within tenant',
    permissions: ALL_NON_WILDCARD,
  },
  {
    code: 'MANAGER',
    name: 'Manager',
    description: 'Store manager overseeing POS, purchasing, inventory, shifts, and branch reports',
    permissions: [
      'dashboard.view',
      'pos.checkout',
      'pos.sell',
      'pos.return',
      'sales.view',
      'sales.cancel',
      'sales.return',
      'cash.view',
      'cash.manage',
      'products.read',
      'products.write',
      'products.view',
      'products.manage',
      'products.export',
      'inventory.read',
      'inventory.view',
      'inventory.adjust',
      'inventory.transfer',
      'inventory.stocktake',
      'purchasing.write',
      'suppliers.view',
      'suppliers.manage',
      'purchases.view',
      'purchases.manage',
      'purchases.receive',
      'purchases.pay',
      'purchases.return',
      'customers.view',
      'customers.manage',
      'customers.collect',
      'expenses.manage',
      'reports.view',
      'reports.export',
      'users.view',
      'org.view',
      'attendance.view',
      'attendance.manage',
      'sync.access',
    ],
  },
  {
    code: 'CASHIER',
    name: 'Cashier',
    description: 'POS cashier handling checkout, shifts, and customer debt collection',
    permissions: [
      'dashboard.view',
      'pos.checkout',
      'pos.sell',
      'sales.view',
      'cash.view',
      'products.read',
      'products.view',
      'customers.view',
      'customers.collect',
      'attendance.manage',
      'sync.access',
    ],
  },
  {
    code: 'INVENTORY_MANAGER',
    name: 'Inventory Manager',
    description: 'Manages catalog, unit conversions, batches, adjustments, and stocktakes',
    permissions: [
      'dashboard.view',
      'products.read',
      'products.write',
      'products.view',
      'products.manage',
      'products.import',
      'products.export',
      'inventory.read',
      'inventory.view',
      'inventory.adjust',
      'inventory.transfer',
      'inventory.stocktake',
      'org.view',
      'reports.view',
      'sync.access',
    ],
  },
  {
    code: 'WAREHOUSE_MANAGER',
    name: 'Warehouse Manager',
    description: 'Manages goods receiving, batch putaway, stock transfers, and warehouse stocktakes',
    permissions: [
      'dashboard.view',
      'products.read',
      'products.view',
      'inventory.read',
      'inventory.view',
      'inventory.adjust',
      'inventory.transfer',
      'inventory.stocktake',
      'suppliers.view',
      'purchases.view',
      'purchases.receive',
      'purchases.return',
      'org.view',
      'sync.access',
    ],
  },
  {
    code: 'ACCOUNTANT',
    name: 'Accountant',
    description: 'Manages double-entry accounting, expenses, ledger reconciliation, and financial reports',
    permissions: [
      'dashboard.view',
      'sales.view',
      'cash.view',
      'suppliers.view',
      'purchases.view',
      'purchases.pay',
      'customers.view',
      'customers.collect',
      'accounting.read',
      'accounting.write',
      'accounting.view',
      'accounting.manage',
      'accounting.journal',
      'accounting.close',
      'expenses.manage',
      'accounting.reports',
      'reports.view',
      'reports.export',
      'audit.view',
    ],
  },
];

/**
 * Default SaaS subscription tiers seeded into `SubscriptionPlan`.
 */
export const DEFAULT_PLANS: PlanDefinition[] = [
  {
    code: 'STARTER',
    name: 'Starter',
    nameAr: 'الباقة الأساسية',
    maxCompanies: 1,
    maxBranches: 1,
    maxWarehouses: 2,
    maxUsers: 5,
    maxPosDevices: 2,
    monthlyPrice: '49.00',
    annualPrice: '490.00',
    featuresJson: {
      multiWarehouse: false,
      doubleEntryGl: false,
      hybridSync: false,
      loyalty: false,
      batchFefo: true,
      stocktaking: false,
      customRoles: false,
      automatedBackups: false,
    },
  },
  {
    code: 'GROWTH',
    name: 'Growth',
    nameAr: 'باقة النمو',
    maxCompanies: 1,
    maxBranches: 5,
    maxWarehouses: 15,
    maxUsers: 25,
    maxPosDevices: 10,
    monthlyPrice: '149.00',
    annualPrice: '1490.00',
    featuresJson: {
      multiWarehouse: true,
      doubleEntryGl: true,
      hybridSync: false,
      loyalty: true,
      batchFefo: true,
      stocktaking: true,
      customRoles: true,
      automatedBackups: true,
    },
  },
  {
    code: 'ENTERPRISE',
    name: 'Enterprise',
    nameAr: 'باقة المؤسسات',
    maxCompanies: 999,
    maxBranches: 999,
    maxWarehouses: 999,
    maxUsers: 999,
    maxPosDevices: 999,
    monthlyPrice: '399.00',
    annualPrice: '3990.00',
    featuresJson: {
      multiWarehouse: true,
      doubleEntryGl: true,
      hybridSync: true,
      loyalty: true,
      batchFefo: true,
      stocktaking: true,
      customRoles: true,
      automatedBackups: true,
    },
  },
];
