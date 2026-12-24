import 'package:flutter/material.dart';

/// Complete bilingual English/Arabic localization helper covering the ERP Shell,
/// Navigation Sections, Top Bar, and BI Dashboard.
class ErpStrings {
  final bool isArabic;

  const ErpStrings._(this.isArabic);

  factory ErpStrings.fromLocale(Locale locale) => ErpStrings._(locale.languageCode == 'ar');

  static ErpStrings of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return ErpStrings._(code == 'ar');
  }

  String t(String en, String ar) => isArabic ? ar : en;

  /// Localized display label for well-known ISO currency codes.
  String currencyLabel(String code) {
    switch (code.toUpperCase()) {
      case 'YER':
        return t('YER', 'ر.ي');
      case 'USD':
        return t('USD', r'$');
      case 'SAR':
        return t('SAR', 'ر.س');
      default:
        return code;
    }
  }

  // Brand & Top Bar
  String get appName => t('Tamwinatak', 'تمويناتك');
  String get allBranches => t('All Branches', 'جميع الفروع');
  String get globalSearchHint => t('Search modules, products, invoices...', 'ابحث عن الوحدات أو المنتجات أو الفواتير...');
  String get quickActions => t('Quick Actions', 'إجراءات سريعة');
  String get notifications => t('Notifications', 'الإشعارات');
  String get signOut => t('Sign Out', 'تسجيل الخروج');
  String get online => t('Online', 'متصل');
  String get offline => t('Offline', 'غير متصل');
  String get syncing => t('Syncing', 'مزامنة');

  // Quick Actions
  String get openPos => t('Open POS', 'فتح نقطة البيع');
  String get addProduct => t('Add Product', 'إضافة منتج');
  String get newPurchase => t('New Purchase', 'فاتورة شراء');
  String get recordExpense => t('Record Expense', 'تسجيل مصروف');

  // Sidebar Section Headers
  String get secOverview => t('OVERVIEW', 'نظرة عامة');
  String get secSales => t('Sales & POS', 'المبيعات ونقطة البيع');
  String get secCustomers => t('Customers', 'العملاء');
  String get secInventory => t('Products & Inventory', 'المنتجات والمخزون');
  String get secProcurement => t('Purchases & Suppliers', 'المشتريات والموردون');
  String get secFinance => t('Finance & Accounting', 'المالية والمحاسبة');
  String get secReports => t('Reports', 'التقارير');
  String get secManagement => t('Management', 'الإدارة');
  String get secSystem => t('System', 'النظام');

  // Sidebar Navigation Items
  String get navDashboard => t('Dashboard', 'لوحة التحكم');
  String get navPos => t('POS', 'نقطة البيع');
  String get navSales => t('Sales', 'المبيعات');
  String get navSalesInvoices => t('Invoices & Orders', 'الفواتير والطلبات');
  String get navSalesReturns => t('Sales Returns', 'مرتجعات المبيعات');
  String get navCustomers => t('Customers', 'العملاء');
  String get navFrozenAccounts => t('Frozen Accounts', 'الحسابات المجمّدة');
  String get navCustomerTransactions => t('Customer Transactions', 'حركات العملاء');
  String get navProducts => t('Products', 'المنتجات');
  String get navCategories => t('Categories', 'التصنيفات');
  String get navInventory => t('Inventory', 'المخزون');
  String get navStockMovements => t('Stock Movements', 'حركات المخزون');
  String get navStockTransfers => t('Stock Transfers', 'تحويلات المخزون');
  String get navStocktaking => t('Stocktaking', 'الجرد المخزني');
  String get navExpiration => t('Expiration Mgmt', 'إدارة الصلاحية');
  String get navPurchases => t('Purchases', 'المشتريات');
  String get navPurchaseOrders => t('Purchase Orders', 'أوامر الشراء');
  String get navGoodsReceiving => t('Goods Receiving', 'استلام البضائع');
  String get navPurchaseReturns => t('Purchase Returns', 'مرتجعات الشراء');
  String get navSuppliers => t('Suppliers', 'الموردون');
  String get navAccounting => t('Accounting', 'المحاسبة');
  String get navChartOfAccounts => t('Chart of Accounts', 'شجرة الحسابات');
  String get navJournalEntries => t('Journal Entries', 'القيود اليومية');
  String get navExpenses => t('Expenses', 'المصروفات');
  String get navCashMgmt => t('Cash Management', 'إدارة النقدية');
  String get navFinancialReports => t('Financial Reports', 'التقارير المالية');
  String get navBranches => t('Branches', 'الفروع');
  String get navWarehouses => t('Warehouses', 'المستودعات');
  String get navUsers => t('Users', 'المستخدمون');
  String get navRoles => t('Roles & Permissions', 'الأدوار والصلاحيات');
  String get navReports => t('Reports', 'التقارير');
  String get navReportSales => t('Sales Report', 'تقرير المبيعات');
  String get navReportPurchases => t('Purchases Report', 'تقرير المشتريات');
  String get navReportProfit => t('Profit Report', 'تقرير الأرباح');
  String get navReportInventory => t('Inventory Report', 'تقرير المخزون');
  String get navReportCustomers => t('Customers Report', 'تقرير العملاء');
  String get navReportSuppliers => t('Suppliers Report', 'تقرير الموردين');
  String get navReportExpenses => t('Expenses Report', 'تقرير المصروفات');
  String get navReportSummary => t('Financial Summary', 'الملخص المالي');
  String get navSync => t('Synchronization', 'المزامنة');
  String get navDevices => t('Devices', 'الأجهزة');
  String get navSubscription => t('Subscription', 'الاشتراك');
  String get navSettings => t('Settings', 'الإعدادات');
  String get navAuditLogs => t('Audit Logs', 'سجل التدقيق');

  // Dashboard
  String welcomeBack(String name) => t('Welcome back, $name', 'مرحباً بعودتك، $name');
  String get dashboardSubtitle => t('Enterprise Retail Operations & Live Analytics', 'عمليات التجزئة المؤسسية والتحليلات المباشرة');
  String get rangeToday => t('Today', 'اليوم');
  String get range7d => t('7 Days', '٧ أيام');
  String get range30d => t('30 Days', '٣٠ يوماً');
  String get rangeCustom => t('Custom', 'مخصص');
  String get refresh => t('Refresh', 'تحديث');
  String get exportReport => t('Export Report', 'تصدير التقرير');
  String get vsPrevious => t('vs prev period', 'مقارنة بالفترة السابقة');

  // 10 KPIs
  String get kpiTotalRevenue => t('Total Revenue', 'إجمالي الإيرادات');
  String get kpiNetProfit => t('Net Profit', 'صافي الربح');
  String get kpiTotalSales => t('Total Sales', 'إجمالي المبيعات');
  String get kpiAov => t('Avg Order Value', 'متوسط قيمة الطلب');
  String get kpiGrossMargin => t('Gross Profit Margin', 'هامش الربح الإجمالي');
  String get kpiTotalProducts => t('Total Products', 'إجمالي المنتجات');
  String get kpiLowStock => t('Low Stock Products', 'منتجات منخفضة المخزون');
  String get kpiExpiring => t('Expiring Products', 'منتجات قريبة الانتهاء');
  String get kpiCustomerDebts => t('Customer Debts', 'ذمم العملاء المستحقة');
  String get kpiOpenShifts => t('Open Cash Sessions', 'جلسات النقد المفتوحة');

  // Dashboard Analytics Sections
  String get revenueAnalytics => t('Revenue Analytics', 'تحليلات الإيرادات');
  String get revenueAnalyticsSub => t('Current vs previous period daily revenue', 'الإيرادات اليومية الحالية مقابل الفترة السابقة');
  String get paymentMethods => t('Sales by Payment Method', 'المبيعات حسب طريقة الدفع');
  String get financialSummary => t('Financial P&L Summary', 'ملخص الأرباح والخسائر');
  String get topProducts => t('Top-Selling Products', 'المنتجات الأكثر مبيعاً');
  String get categoryPerformance => t('Category Performance', 'أداء التصنيفات');
  String get inventoryHealth => t('Inventory Alerts & Valuation', 'تنبيهات المخزون والتقييم');
  String get branchComparison => t('Branch Performance Comparison', 'مقارنة أداء الفروع');
  String get cashierPerformance => t('Sales by Cashier', 'المبيعات حسب الكاشير');

  // Auth, Password Lifecycle & Subscription
  String get username => t('Username', 'اسم المستخدم');
  String get password => t('Password', 'كلمة المرور');
  String get signIn => t('Sign In', 'تسجيل الدخول');
  String get rememberMe => t('Keep me signed in (30 days)', 'إبقائي مسجلاً للدخول (٣٠ يوماً)');
  String get forgotPassword => t('Forgot password?', 'نسيت كلمة المرور؟');
  String get changePassword => t('Change Password', 'تغيير كلمة المرور');
  String get currentPassword => t('Current Password', 'كلمة المرور الحالية');
  String get newPassword => t('New Password', 'كلمة المرور الجديدة');
  String get confirmPassword => t('Confirm Password', 'تأكيد كلمة المرور');
  String get passwordUpdated => t('Password updated successfully', 'تم تحديث كلمة المرور بنجاح');
  String get mustChangePasswordNotice => t(
        'A password update is required before continuing.',
        'يرجى تحديث كلمة المرور قبل المتابعة.',
      );
  String get markRead => t('Mark read', 'تحديد كمقروء');
  String get subscriptionTitle => t('Subscription & Quotas', 'الاشتراك والحدود');
  String get activePlan => t('Active Plan', 'الباقة الحالية');
  String get upgradePlan => t('Switch Plan', 'تغيير الباقة');
  String get branchesQuota => t('Branches Usage', 'استخدام الفروع');
  String get warehousesQuota => t('Warehouses Usage', 'استخدام المستودعات');
  String get usersQuota => t('Users Usage', 'استخدام المستخدمين');
  String get devicesQuota => t('POS Devices Usage', 'استخدام أجهزة البيع');
}
