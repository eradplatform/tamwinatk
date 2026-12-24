import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';

/// Fetches live Trial Balance from GET /accounting/trial-balance.
final trialBalanceProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/accounting/trial-balance');
  return res.data as List<dynamic>;
});

/// Fetches recent double-entry journal entries from GET /journal-entries.
final journalEntriesProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/journal-entries');
  return res.data as List<dynamic>;
});

/// Fetches live Profit & Loss summary from GET /accounting/profit-loss.
final profitLossProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/accounting/profit-loss');
  return res.data as Map<String, dynamic>;
});

/// Fetches live Balance Sheet summary from GET /accounting/balance-sheet.
final balanceSheetProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/accounting/balance-sheet');
  return res.data as Map<String, dynamic>;
});

/// Fetches fiscal accounting periods from GET /accounting/periods.
final accountingPeriodsProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/accounting/periods');
  return res.data as List<dynamic>;
});

/// Fetches operational expenses & income from GET /expenses-income.
final expensesIncomeProvider = FutureProvider.autoDispose<List<dynamic>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/expenses-income');
  return res.data as List<dynamic>;
});

/// 5-Tab Commercial Accounting Workspace covering Trial Balance & Chart of Accounts,
/// Double-Entry Journal Entries, Profit & Loss, Balance Sheet, and Periods & Expenses.
class AccountingScreen extends ConsumerStatefulWidget {
  final int initialIndex;

  const AccountingScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends ConsumerState<AccountingScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 4),
    );
  }

  @override
  void didUpdateWidget(covariant AccountingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      final target = widget.initialIndex.clamp(0, 4);
      if (_tabController.index != target) _tabController.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(trialBalanceProvider);
    ref.invalidate(journalEntriesProvider);
    ref.invalidate(profitLossProvider);
    ref.invalidate(balanceSheetProvider);
    ref.invalidate(accountingPeriodsProvider);
    ref.invalidate(expensesIncomeProvider);
  }

  String _errMsg(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join(', ') : msg.toString();
      }
      return error.message ?? error.toString();
    }
    return error.toString();
  }

  Future<void> _openCreateAccountDialog() async {
    final strings = ErpStrings.of(context);
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final nameArCtrl = TextEditingController();
    String type = 'ASSET';
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Add GL Account', 'إضافة حساب في دليل الحسابات'),
      maxWidth: 440,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(label: strings.t('Account Code', 'رمز الحساب'), controller: codeCtrl, hintText: '1050'),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Account Name (EN)', 'اسم الحساب (إنجليزي)'), controller: nameCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Account Name (AR)', 'اسم الحساب (عربي)'), controller: nameArCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('Account Type', 'نوع الحساب'),
              value: type,
              items: [
                DropdownMenuItem(value: 'ASSET', child: Text(strings.t('ASSET', 'أصل'))),
                DropdownMenuItem(value: 'LIABILITY', child: Text(strings.t('LIABILITY', 'التزام'))),
                DropdownMenuItem(value: 'EQUITY', child: Text(strings.t('EQUITY', 'حقوق ملكية'))),
                DropdownMenuItem(value: 'REVENUE', child: Text(strings.t('REVENUE', 'إيراد'))),
                DropdownMenuItem(value: 'EXPENSE', child: Text(strings.t('EXPENSE', 'مصروف'))),
              ],
              onChanged: (v) {
                if (v != null) setModalState(() => type = v);
              },
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Create Account', 'إنشاء الحساب'),
                  isLoading: saving,
                  onPressed: () async {
                    if (codeCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post('/accounts', data: {
                        'code': codeCtrl.text.trim(),
                        'name': nameCtrl.text.trim(),
                        if (nameArCtrl.text.trim().isNotEmpty) 'nameAr': nameArCtrl.text.trim(),
                        'type': type,
                      });
                      _refreshAll();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (e) {
                      setModalState(() => saving = false);
                      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCreatePeriodDialog() async {
    final strings = ErpStrings.of(context);
    final now = DateTime.now();
    final nameCtrl = TextEditingController(text: '${now.year}-${now.month.toString().padLeft(2, '0')}');
    final startCtrl = TextEditingController(
      text: DateTime(now.year, now.month, 1).toUtc().toIso8601String(),
    );
    final endCtrl = TextEditingController(
      text: DateTime(now.year, now.month + 1, 0, 23, 59, 59).toUtc().toIso8601String(),
    );
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Open Fiscal Period', 'فتح فترة مالية'),
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(label: strings.t('Period Name', 'اسم الفترة'), controller: nameCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Start Date (ISO-8601)', 'تاريخ البداية (ISO-8601)'), controller: startCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('End Date (ISO-8601)', 'تاريخ النهاية (ISO-8601)'), controller: endCtrl),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Open Period', 'فتح الفترة'),
                  isLoading: saving,
                  onPressed: () async {
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post('/accounting/periods', data: {
                        'name': nameCtrl.text.trim(),
                        'startDate': startCtrl.text.trim(),
                        'endDate': endCtrl.text.trim(),
                      });
                      _refreshAll();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (e) {
                      setModalState(() => saving = false);
                      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openExpenseDialog() async {
    final strings = ErpStrings.of(context);
    final workspace = await ref.read(workspaceInfoProvider.future);
    final accounts = ref.read(trialBalanceProvider).valueOrNull ?? [];
    if (!mounted || workspace.branches.isEmpty || accounts.isEmpty) return;

    String branchId = workspace.branches.first.id;
    String accountId = (accounts.first as Map)['accountId'].toString();
    String type = 'EXPENSE';
    final amountCtrl = TextEditingController(text: '100.00');
    final descCtrl = TextEditingController();
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Record Expense / Income', 'تسجيل مصروف / إيراد'),
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpDropdown<String>(
              label: strings.t('Branch', 'الفرع'),
              value: branchId,
              items: workspace.branches
                  .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setModalState(() => branchId = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('Type', 'النوع'),
              value: type,
              items: [
                DropdownMenuItem(value: 'EXPENSE', child: Text(strings.t('EXPENSE', 'مصروف'))),
                DropdownMenuItem(value: 'INCOME', child: Text(strings.t('INCOME', 'إيراد'))),
              ],
              onChanged: (v) {
                if (v != null) setModalState(() => type = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('GL Account', 'حساب الأستاذ العام'),
              value: accountId,
              items: accounts
                  .map(
                    (a) => DropdownMenuItem(
                      value: (a as Map)['accountId'].toString(),
                      child: Text('${a['code']} · ${a['name']}'),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setModalState(() => accountId = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Amount', 'المبلغ'), controller: amountCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Description', 'الوصف'), controller: descCtrl),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Post Entry', 'ترحيل القيد'),
                  isLoading: saving,
                  onPressed: () async {
                    if (descCtrl.text.trim().isEmpty) return;
                    setModalState(() => saving = true);
                    try {
                      await ref.read(dioProvider).post('/expenses-income', data: {
                        'branchId': branchId,
                        'accountId': accountId,
                        'type': type,
                        'amount': amountCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                      });
                      _refreshAll();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } catch (e) {
                      setModalState(() => saving = false);
                      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final tbAsync = ref.watch(trialBalanceProvider);
    final jeAsync = ref.watch(journalEntriesProvider);
    final plAsync = ref.watch(profitLossProvider);
    final bsAsync = ref.watch(balanceSheetProvider);
    final periodsAsync = ref.watch(accountingPeriodsProvider);
    final expAsync = ref.watch(expensesIncomeProvider);

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Accounting & Financial Statements', 'المحاسبة والقوائم المالية'),
            subtitle: strings.t(
              'Double-entry GL, Trial Balance, P&L, Balance Sheet, fiscal period locks & expenses',
              'دفتر الأستاذ المزدوج، ميزان المراجعة، الأرباح والخسائر، الميزانية العمومية، إقفال الفترات والمصروفات',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.refresh,
                  onPressed: _refreshAll,
                ),
                ErpButton(
                  label: strings.t('Add Account', 'إضافة حساب'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.account_tree_outlined,
                  onPressed: _openCreateAccountDialog,
                ),
                ErpButton(
                  label: strings.t('Open Period', 'فتح فترة'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.calendar_month_outlined,
                  onPressed: _openCreatePeriodDialog,
                ),
                ErpButton(
                  label: strings.t('Record Expense', 'تسجيل مصروف'),
                  icon: Icons.payments_outlined,
                  onPressed: _openExpenseDialog,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.sm),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(text: strings.t('Trial Balance & CoA', 'ميزان المراجعة ودليل الحسابات')),
                Tab(text: strings.t('Journal Entries', 'القيود اليومية')),
                Tab(text: strings.t('Profit & Loss', 'الأرباح والخسائر')),
                Tab(text: strings.t('Balance Sheet', 'الميزانية العمومية')),
                Tab(text: strings.t('Periods & Expenses', 'الفترات والمصروفات')),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
              ],
            ),
          ),
        ],
        body: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Trial Balance
                tbAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Trial Balance', 'ميزان المراجعة'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(trialBalanceProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows.cast<Map<String, dynamic>>(),
                      emptyTitle: strings.t('No GL accounts configured', 'لا توجد حسابات مهيأة في دليل الحسابات'),
                      searchHint: strings.t('Search code or account name...', 'ابحث برمز الحساب أو اسمه...'),
                      searchFilter: (r, q) =>
                          (r['code'] ?? '').toString().toLowerCase().contains(q) ||
                          (r['name'] ?? '').toString().toLowerCase().contains(q),
                      columns: [
                        ErpColumn(label: strings.t('CODE', 'الرمز'), cellBuilder: (r) => Text(r['code']?.toString() ?? '', style: ErpTypography.tabular(context))),
                        ErpColumn(label: strings.t('ACCOUNT', 'الحساب'), cellBuilder: (r) => Text(r['name']?.toString() ?? '', style: ErpTypography.h3(context))),
                        ErpColumn(
                          label: strings.t('TYPE', 'النوع'),
                          cellBuilder: (r) => ErpBadge(label: r['type']?.toString() ?? '', tone: ErpBadgeTone.info),
                        ),
                        ErpColumn(label: strings.t('DEBIT', 'مدين'), numeric: true, cellBuilder: (r) => Text(r['debit']?.toString() ?? '0', style: ErpTypography.tabular(context))),
                        ErpColumn(label: strings.t('CREDIT', 'دائن'), numeric: true, cellBuilder: (r) => Text(r['credit']?.toString() ?? '0', style: ErpTypography.tabular(context))),
                        ErpColumn(label: strings.t('BALANCE', 'الرصيد'), numeric: true, cellBuilder: (r) => Text(r['balance']?.toString() ?? '0', style: ErpTypography.tabular(context, weight: FontWeight.w600))),
                      ],
                    ),
                  ),
                ),

                // Tab 2: Journal Entries
                jeAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Journal Entries', 'القيود اليومية'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(journalEntriesProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows.cast<Map<String, dynamic>>(),
                      emptyTitle: strings.t('No journal entries posted', 'لا توجد قيود يومية مرحلة'),
                      columns: [
                        ErpColumn(label: strings.t('VOUCHER', 'رقم السند'), cellBuilder: (r) => Text(r['entryNumber']?.toString() ?? '', style: ErpTypography.tabular(context))),
                        ErpColumn(label: strings.t('REF TYPE', 'نوع المرجع'), cellBuilder: (r) => ErpBadge(label: r['referenceType']?.toString() ?? '', tone: ErpBadgeTone.neutral)),
                        ErpColumn(label: strings.t('DESCRIPTION', 'الوصف'), cellBuilder: (r) => Text(r['description']?.toString() ?? '')),
                        ErpColumn(
                          label: strings.t('LINES', 'السطور'),
                          numeric: true,
                          cellBuilder: (r) => Text('${(r['lines'] as List?)?.length ?? 0}'),
                        ),
                      ],
                    ),
                  ),
                ),

                // Tab 3: Profit & Loss
                plAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Profit & Loss', 'الأرباح والخسائر'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(profitLossProvider),
                  ),
                  data: (pl) {
                    final accts = (pl['accounts'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(
                            builder: (ctx, c) {
                              final cols = c.maxWidth >= 720 ? 3 : 1;
                              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                              return Wrap(
                                spacing: ErpSpacing.sm,
                                runSpacing: ErpSpacing.sm,
                                children: [
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Revenue', 'الإيرادات'),
                                      value: pl['revenue']?.toString() ?? '0',
                                      icon: Icons.trending_up,
                                      iconColor: ErpColors.success,
                                    ),
                                  ),
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Expenses & COGS', 'المصروفات وتكلفة البضاعة'),
                                      value: pl['expense']?.toString() ?? '0',
                                      icon: Icons.trending_down,
                                      iconColor: ErpColors.warning,
                                    ),
                                  ),
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Net Profit', 'صافي الربح'),
                                      value: pl['netProfit']?.toString() ?? '0',
                                      icon: Icons.account_balance,
                                      iconColor: ErpColors.primary,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: ErpSpacing.md),
                          ErpDataTable<Map<String, dynamic>>(
                            rows: accts,
                            emptyTitle: strings.t('No P&L postings in period', 'لا توجد قيود أرباح وخسائر في هذه الفترة'),
                            columns: [
                              ErpColumn(label: strings.t('CODE', 'الرمز'), cellBuilder: (r) => Text(r['code']?.toString() ?? '', style: ErpTypography.tabular(context))),
                              ErpColumn(label: strings.t('ACCOUNT', 'الحساب'), cellBuilder: (r) => Text(r['name']?.toString() ?? '')),
                              ErpColumn(label: strings.t('TYPE', 'النوع'), cellBuilder: (r) => ErpBadge(label: r['type']?.toString() ?? '', tone: ErpBadgeTone.info)),
                              ErpColumn(label: strings.t('AMOUNT', 'المبلغ'), numeric: true, cellBuilder: (r) => Text(r['amount']?.toString() ?? '0', style: ErpTypography.tabular(context, weight: FontWeight.w600))),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),

                // Tab 4: Balance Sheet
                bsAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Balance Sheet', 'الميزانية العمومية'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(balanceSheetProvider),
                  ),
                  data: (bs) {
                    final assets = (bs['assets'] as Map?) ?? {};
                    final liabilities = (bs['liabilities'] as Map?) ?? {};
                    final equity = (bs['equity'] as Map?) ?? {};
                    final balanced = bs['balanced'] == true;
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ErpCard(
                            child: Row(
                              children: [
                                Text(strings.t('Accounting Equation Status', 'حالة المعادلة المحاسبية'), style: ErpTypography.h3(context)),
                                const Spacer(),
                                ErpBadge(
                                  label: balanced
                                      ? strings.t('BALANCED (Assets = L + E)', 'متوازنة (الأصول = الالتزامات + حقوق الملكية)')
                                      : strings.t('UNBALANCED', 'غير متوازنة'),
                                  tone: balanced ? ErpBadgeTone.success : ErpBadgeTone.danger,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: ErpSpacing.sm),
                          LayoutBuilder(
                            builder: (ctx, c) {
                              final cols = c.maxWidth >= 720 ? 3 : 1;
                              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                              return Wrap(
                                spacing: ErpSpacing.sm,
                                runSpacing: ErpSpacing.sm,
                                children: [
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Total Assets', 'إجمالي الأصول'),
                                      value: assets['total']?.toString() ?? '0',
                                      icon: Icons.account_balance_wallet,
                                    ),
                                  ),
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Total Liabilities', 'إجمالي الالتزامات'),
                                      value: liabilities['total']?.toString() ?? '0',
                                      icon: Icons.receipt_outlined,
                                      iconColor: ErpColors.warning,
                                    ),
                                  ),
                                  SizedBox(
                                    width: w,
                                    child: ErpKpiCard(
                                      label: strings.t('Total Equity (incl. Retained)', 'إجمالي حقوق الملكية (شامل الأرباح المحتجزة)'),
                                      value: equity['total']?.toString() ?? '0',
                                      icon: Icons.pie_chart_outline,
                                      iconColor: ErpColors.success,
                                      subtitle: strings.t(
                                        'Retained: ${equity['retainedEarnings'] ?? '0'}',
                                        'الأرباح المحتجزة: ${equity['retainedEarnings'] ?? '0'}',
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),

                // Tab 5: Periods & Expenses
                SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(strings.t('Fiscal Accounting Periods', 'الفترات المحاسبية المالية'), style: ErpTypography.h3(context)),
                      const SizedBox(height: ErpSpacing.xs),
                      periodsAsync.when(
                        loading: () => const ErpLoadingState(),
                        error: (e, _) => ErpErrorState(
                          title: strings.t('Periods', 'الفترات'),
                          message: _errMsg(e),
                          onRetry: () => ref.invalidate(accountingPeriodsProvider),
                        ),
                        data: (rows) => ErpDataTable<Map<String, dynamic>>(
                          rows: rows.cast<Map<String, dynamic>>(),
                          emptyTitle: strings.t('No accounting periods configured (open by default)', 'لا توجد فترات محاسبية مهيأة (مفتوحة افتراضياً)'),
                          columns: [
                            ErpColumn(label: strings.t('PERIOD', 'الفترة'), cellBuilder: (r) => Text(r['name']?.toString() ?? '', style: ErpTypography.h3(context))),
                            ErpColumn(
                              label: strings.t('STATUS', 'الحالة'),
                              cellBuilder: (r) => ErpBadge(
                                label: r['status']?.toString() ?? 'OPEN',
                                tone: r['status'] == 'OPEN' ? ErpBadgeTone.success : ErpBadgeTone.danger,
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('ACTION', 'الإجراء'),
                              cellBuilder: (r) {
                                final isOpen = r['status'] == 'OPEN';
                                return ErpButton(
                                  label: isOpen ? strings.t('Close Period', 'إغلاق الفترة') : strings.t('Reopen Period', 'إعادة فتح الفترة'),
                                  variant: isOpen ? ErpButtonVariant.danger : ErpButtonVariant.secondary,
                                  onPressed: () async {
                                    try {
                                      await ref.read(dioProvider).post(
                                        '/accounting/periods/${r['id']}/${isOpen ? 'close' : 'reopen'}',
                                      );
                                      _refreshAll();
                                    } catch (e) {
                                      if (!mounted) return;
                                      ErpToast.show(this.context, _errMsg(e), tone: ErpBadgeTone.danger);
                                    }
                                  },
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: ErpSpacing.md),
                      Text(strings.t('Expenses & Other Income', 'المصروفات والإيرادات الأخرى'), style: ErpTypography.h3(context)),
                      const SizedBox(height: ErpSpacing.xs),
                      expAsync.when(
                        loading: () => const ErpLoadingState(),
                        error: (e, _) => ErpErrorState(
                          title: strings.t('Expenses & Income', 'المصروفات والإيرادات'),
                          message: _errMsg(e),
                          onRetry: () => ref.invalidate(expensesIncomeProvider),
                        ),
                        data: (rows) => ErpDataTable<Map<String, dynamic>>(
                          rows: rows.cast<Map<String, dynamic>>(),
                          emptyTitle: strings.t('No expense or income entries recorded', 'لا توجد قيود مصروفات أو إيرادات مسجلة'),
                          columns: [
                            ErpColumn(
                              label: strings.t('TYPE', 'النوع'),
                              cellBuilder: (r) => ErpBadge(
                                label: r['type']?.toString() ?? '',
                                tone: r['type'] == 'INCOME' ? ErpBadgeTone.success : ErpBadgeTone.danger,
                              ),
                            ),
                            ErpColumn(label: strings.t('DESCRIPTION', 'الوصف'), cellBuilder: (r) => Text(r['description']?.toString() ?? '')),
                            ErpColumn(
                              label: strings.t('AMOUNT', 'المبلغ'),
                              numeric: true,
                              cellBuilder: (r) => Text(r['amount']?.toString() ?? '0', style: ErpTypography.tabular(context, weight: FontWeight.w600)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  }
}
