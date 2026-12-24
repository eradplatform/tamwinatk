import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'add_transaction_dialog.dart';
import 'customers_screen.dart';
import 'edit_customer_dialog.dart';

/// Fetches one aggregated account row per customer (balance, movement totals,
/// transaction count, last movement) from GET /customers/transactions/summary.
final customerTransactionSummaryProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, search) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/customers/transactions/summary', queryParameters: {
    if (search.isNotEmpty) 'search': search,
  });
  return ((res.data as Map<String, dynamic>?)?['items'] as List<dynamic>? ?? [])
      .cast<Map<String, dynamic>>();
});

class CustomerTransactionsScreen extends ConsumerStatefulWidget {
  const CustomerTransactionsScreen({super.key});

  @override
  ConsumerState<CustomerTransactionsScreen> createState() => _CustomerTransactionsScreenState();
}

class _CustomerTransactionsScreenState extends ConsumerState<CustomerTransactionsScreen> {
  String _search = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _errMsg(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        final m = data['message'];
        return m is List ? m.join(', ') : m.toString();
      }
      return e.message ?? e.toString();
    }
    return e.toString();
  }

  String _fmtDate(String? raw) {
    final dt = DateTime.tryParse(raw ?? '');
    if (dt == null) return '-';
    return DateFormat('yyyy-MM-dd  hh:mm a').format(dt.toLocal());
  }

  String _fmtAmount(dynamic value) {
    final n = double.tryParse((value ?? '0').toString()) ?? 0;
    return n.toStringAsFixed(2);
  }

  String _fmtMoney(dynamic value) {
    final n = double.tryParse((value ?? '0').toString()) ?? 0;
    return NumberFormat('#,##0.00', 'en').format(n);
  }

  int _count(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '0').toString()) ?? 0;
  }

  /// Opens the manual ledger-entry dialog and refreshes the table on success.
  Future<void> _openAddTransaction() async {
    final strings = ErpStrings.of(context);
    final added = await showErpDialog<bool>(
      context: context,
      title: strings.t('New Transaction', 'حركة جديدة'),
      subtitle: strings.t(
        'Record a payment or debt on a customer account',
        'تسجيل دفعة أو دين على حساب العميل',
      ),
      maxWidth: 520,
      builder: (_) => const AddTransactionDialog(),
    );
    if (added != true || !mounted) return;
    _refresh();
    ErpToast.show(
      context,
      strings.t('Transaction saved', 'تم حفظ الحركة'),
      tone: ErpBadgeTone.success,
    );
  }

  /// Invalidates the summary and directory so every view reflects a mutation.
  void _refresh() {
    ref.invalidate(customerTransactionSummaryProvider);
    ref.invalidate(customersDirectoryProvider);
  }

  /// Opens the add-transaction dialog with the tapped customer preselected.
  Future<void> _addTransactionFor(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final added = await showErpDialog<bool>(
      context: context,
      title: strings.t('New Transaction', 'حركة جديدة'),
      subtitle: strings.t(
        'Record a payment or debt for ${customer['name']}',
        'تسجيل دفعة أو دين للعميل ${customer['name']}',
      ),
      maxWidth: 520,
      builder: (_) => AddTransactionDialog(
        initialCustomerId: customer['id'].toString(),
      ),
    );
    if (added != true || !mounted) return;
    _refresh();
    ErpToast.show(
      context,
      strings.t('Transaction saved', 'تم حفظ الحركة'),
      tone: ErpBadgeTone.success,
    );
  }

  /// Opens the shared edit dialog for the tapped customer.
  Future<void> _editCustomer(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final updated = await showErpDialog<bool>(
      context: context,
      title: strings.t('Edit Customer', 'تعديل العميل'),
      maxWidth: 480,
      builder: (_) => EditCustomerDialog(customer: customer),
    );
    if (updated != true || !mounted) return;
    _refresh();
    ErpToast.show(
      context,
      strings.t('Customer updated', 'تم تحديث العميل'),
      tone: ErpBadgeTone.success,
    );
  }

  /// Freezes or unfreezes the tapped customer's balance after confirmation.
  Future<void> _toggleFreeze(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final frozen = customer['isBalanceFrozen'] == true;
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: frozen
          ? strings.t('Unfreeze Balance', 'إلغاء تجميد الرصيد')
          : strings.t('Freeze Balance', 'تجميد الرصيد'),
      message: frozen
          ? strings.t(
              'Allow balance changes for ${customer['name']} again?',
              'السماح بتغيير رصيد ${customer['name']} مرة أخرى؟',
            )
          : strings.t(
              'Freezing blocks all balance changes for ${customer['name']} until it is unfrozen.',
              'التجميد يمنع أي تغيير على رصيد ${customer['name']} حتى إلغاء التجميد.',
            ),
      confirmLabel: frozen
          ? strings.t('Unfreeze', 'إلغاء التجميد')
          : strings.t('Freeze', 'تجميد'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: !frozen,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).patch(
            '/customers/${customer['id']}/freeze',
            data: {'frozen': !frozen},
          );
      _refresh();
      if (mounted) {
        ErpToast.show(
          context,
          frozen
              ? strings.t('Balance unfrozen', 'تم إلغاء تجميد الرصيد')
              : strings.t('Balance frozen', 'تم تجميد الرصيد'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  /// Settles the whole outstanding balance of the tapped customer.
  Future<void> _settleAccount(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final balance = double.tryParse((customer['balance'] ?? '0').toString()) ?? 0;
    if (balance <= 0) {
      ErpToast.show(
        context,
        strings.t('No outstanding balance to settle', 'لا يوجد رصيد مستحق للتصفية'),
        tone: ErpBadgeTone.info,
      );
      return;
    }
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Settle Account', 'تصفية الحساب'),
      message: strings.t(
        'Collect the full outstanding balance of ${balance.toStringAsFixed(2)} from ${customer['name']}?',
        'تحصيل كامل الرصيد المستحق ${balance.toStringAsFixed(2)} من ${customer['name']}؟',
      ),
      confirmLabel: strings.t('Settle', 'تصفية'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).post('/customers/${customer['id']}/settle');
      _refresh();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Account settled', 'تم تصفية الحساب'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  /// Deactivates the tapped customer after an explicit confirmation.
  Future<void> _deleteCustomer(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Delete Customer', 'حذف العميل'),
      message: strings.t(
        'Delete ${customer['name']}? The account will be deactivated and hidden from the list, while its ledger is preserved.',
        'حذف ${customer['name']}؟ سيتم تعطيل الحساب وإخفاؤه من القائمة مع الحفاظ على كشف الحساب.',
      ),
      confirmLabel: strings.t('Delete', 'حذف'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref.read(dioProvider).delete('/customers/${customer['id']}');
      _refresh();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Customer deleted', 'تم حذف العميل'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Widget _actionMenuItem(
    BuildContext context,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: ErpSpacing.xs),
        Text(label, style: ErpTypography.body(context).copyWith(color: color)),
      ],
    );
  }

  /// Row-level procedures menu mirroring the customers directory screen.
  Widget _actionRow(Map<String, dynamic> customer, ErpStrings strings) {
    final frozen = customer['isBalanceFrozen'] == true;
    return PopupMenuButton<String>(
      key: Key('tx-actions-${customer['id']}'),
      tooltip: strings.t('Actions', 'إجراءات'),
      icon: const Icon(Icons.more_vert, size: 18),
      onSelected: (action) {
        switch (action) {
          case 'profile':
            context.push('/customers/${customer['id']}');
          case 'add':
            _addTransactionFor(customer);
          case 'edit':
            _editCustomer(customer);
          case 'freeze':
            _toggleFreeze(customer);
          case 'settle':
            _settleAccount(customer);
          case 'delete':
            _deleteCustomer(customer);
        }
      },
      itemBuilder: (menuCtx) => [
        PopupMenuItem(
          value: 'profile',
          child: _actionMenuItem(
            menuCtx,
            Icons.person_outline,
            strings.t('View Profile', 'عرض الملف'),
          ),
        ),
        PopupMenuItem(
          value: 'add',
          child: _actionMenuItem(
            menuCtx,
            Icons.add_circle_outline,
            strings.t('Add Transaction', 'إضافة حركة'),
          ),
        ),
        PopupMenuItem(
          value: 'edit',
          child: _actionMenuItem(
            menuCtx,
            Icons.edit_outlined,
            strings.t('Edit', 'تعديل'),
          ),
        ),
        PopupMenuItem(
          value: 'freeze',
          child: _actionMenuItem(
            menuCtx,
            frozen ? Icons.lock_open_outlined : Icons.lock_outline,
            frozen
                ? strings.t('Unfreeze Balance', 'إلغاء تجميد الرصيد')
                : strings.t('Freeze Balance', 'تجميد الرصيد'),
            color: frozen ? ErpColors.success : ErpColors.warning,
          ),
        ),
        PopupMenuItem(
          value: 'settle',
          child: _actionMenuItem(
            menuCtx,
            Icons.price_check_outlined,
            strings.t('Settle Account', 'تصفية الحساب'),
            color: ErpColors.success,
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: _actionMenuItem(
            menuCtx,
            Icons.delete_outline,
            strings.t('Delete', 'حذف'),
            color: ErpColors.danger,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    // Load the full summary once, then filter locally so search is instant.
    final async = ref.watch(customerTransactionSummaryProvider(''));
    final allRows = async.valueOrNull ?? const <Map<String, dynamic>>[];
    final query = _search.toLowerCase();
    final rows = query.isEmpty
        ? allRows
        : allRows.where((row) {
            bool hit(String field) =>
                (row[field] ?? '').toString().toLowerCase().contains(query);
            return hit('name') || hit('nameAr') || hit('code') || hit('phone');
          }).toList();
    var totalDebt = 0.0;
    var totalPaid = 0.0;
    var totalMovements = 0;
    for (final row in rows) {
      totalDebt += double.tryParse((row['totalDebit'] ?? '0').toString()) ?? 0;
      totalPaid += double.tryParse((row['totalCredit'] ?? '0').toString()) ?? 0;
      totalMovements += _count(row['transactionCount']);
    }
    final netMovement = totalDebt - totalPaid;
    final debtText = _fmtMoney(totalDebt);
    final paidText = _fmtMoney(totalPaid);
    final netText = _fmtMoney(netMovement);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.t('Customer Transactions', 'حركات العملاء'),
            subtitle: strings.t(
              'One row per customer with their account totals and last movement',
              'صف واحد لكل عميل مع إجماليات الحساب وآخر حركة',
            ),
            trailing: ErpButton(
              label: strings.t('Add Transaction', 'إضافة حركة'),
              icon: Icons.add,
              onPressed: _openAddTransaction,
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 1200 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('kpi-total-debt'),
                      label: strings.t('Total Debts', 'إجمالي الديون'),
                      value: strings.t('$debtText YER', '$debtText ر.ي'),
                      icon: Icons.trending_up,
                      iconColor: ErpColors.warning,
                      subtitle: strings.t(
                        'Across ${rows.length} customers',
                        'عبر ${rows.length} عميل',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('kpi-total-paid'),
                      label: strings.t('Total Payments', 'إجمالي المدفوعات'),
                      value: strings.t('$paidText YER', '$paidText ر.ي'),
                      icon: Icons.south_west,
                      iconColor: ErpColors.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('kpi-net-movement'),
                      label: strings.t('Net Movement', 'صافي الحركة'),
                      value: strings.t('$netText YER', '$netText ر.ي'),
                      icon: Icons.balance,
                      iconColor: netMovement > 0
                          ? ErpColors.warning
                          : (netMovement < 0 ? ErpColors.success : ErpColors.info),
                      subtitle: strings.t('Debts minus payments', 'الديون ناقص المدفوعات'),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      key: const Key('kpi-total-movements'),
                      label: strings.t('Total Transactions', 'إجمالي الحركات'),
                      value: '$totalMovements',
                      icon: Icons.receipt_long_outlined,
                      iconColor: ErpColors.info,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: ErpSpacing.sm,
            runSpacing: ErpSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 340,
                child: TextField(
                  key: const Key('customer-summary-search'),
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search, size: 18),
                    hintText: strings.t(
                      'Search customer name / code / phone...',
                      'ابحث باسم العميل / الكود / الهاتف...',
                    ),
                    isDense: true,
                    suffixIcon: VoiceMicButton(
                      controller: _searchCtrl,
                      onTextRecognized: (v) => setState(() => _search = v.trim()),
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
              ErpButton(
                label: strings.t('Reset', 'إعادة تعيين'),
                variant: ErpButtonVariant.secondary,
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _search = '');
                },
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          async.when(
              loading: () => const ErpLoadingState(),
              error: (e, _) => ErpErrorState(
                title: strings.t('Customer Transactions', 'حركات العملاء'),
                message: _errMsg(e),
                onRetry: () => ref.invalidate(customerTransactionSummaryProvider('')),
              ),
              data: (_) {
                return ErpDataTable<Map<String, dynamic>>(
                    rows: rows,
                    emptyTitle: strings.t('No customers found', 'لا يوجد عملاء'),
                    onRowTap: (row) => context.push('/customers/${row['id']}'),
                    columns: [
                      ErpColumn(
                        label: strings.t('CUSTOMER', 'العميل'),
                        cellBuilder: (r) {
                          final name = (r['name'] ?? '').toString();
                          final code = (r['code'] ?? '').toString();
                          final frozen = r['isBalanceFrozen'] == true;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      name.isEmpty ? '-' : name,
                                      style: ErpTypography.h3(context),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (frozen) ...[
                                    const SizedBox(width: ErpSpacing.xs),
                                    ErpBadge(
                                      label: strings.t('Frozen', 'مجمّد'),
                                      tone: ErpBadgeTone.danger,
                                    ),
                                  ],
                                ],
                              ),
                              if (code.isNotEmpty)
                                Text(code, style: ErpTypography.caption(context)),
                            ],
                          );
                        },
                      ),
                      ErpColumn(
                        label: strings.t('PHONE', 'الهاتف'),
                        cellBuilder: (r) {
                          final phone = (r['phone'] ?? '').toString();
                          return Text(
                            phone.isEmpty ? '-' : phone,
                            style: ErpTypography.body(context),
                          );
                        },
                      ),
                      ErpColumn(
                        label: strings.t('TRANSACTIONS', 'الحركات'),
                        numeric: true,
                        cellBuilder: (r) => Text(
                          (r['transactionCount'] ?? 0).toString(),
                          style: ErpTypography.tabular(context),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('TOTAL DEBT', 'إجمالي الدين'),
                        numeric: true,
                        cellBuilder: (r) => Text(
                          _fmtAmount(r['totalDebit']),
                          style: ErpTypography.tabular(context, weight: FontWeight.w600)
                              .copyWith(color: ErpColors.warning),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('TOTAL PAID', 'إجمالي المسدد'),
                        numeric: true,
                        cellBuilder: (r) => Text(
                          _fmtAmount(r['totalCredit']),
                          style: ErpTypography.tabular(context, weight: FontWeight.w600)
                              .copyWith(color: ErpColors.success),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('BALANCE', 'الرصيد'),
                        numeric: true,
                        cellBuilder: (r) {
                          final balance = double.tryParse((r['balance'] ?? '0').toString()) ?? 0;
                          final color = balance > 0
                              ? ErpColors.warning
                              : (balance < 0 ? ErpColors.success : null);
                          return Text(
                            _fmtAmount(r['balance']),
                            style: ErpTypography.tabular(context, weight: FontWeight.w700)
                                .copyWith(color: color),
                          );
                        },
                      ),
                      ErpColumn(
                        label: strings.t('LAST MOVEMENT', 'آخر حركة'),
                        cellBuilder: (r) => Text(
                          _fmtDate(r['lastTransactionAt']?.toString()),
                          style: ErpTypography.caption(context),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('ACTIONS', 'إجراءات'),
                        cellBuilder: (r) => _actionRow(r, strings),
                      ),
                    ],
                  );
              },
            ),
        ],
      ),
    );
  }
}
