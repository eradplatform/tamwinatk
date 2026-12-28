import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'customer_statement_dialog.dart';
import 'edit_customer_dialog.dart';

/// Fetches paginated active customers from GET /customers.
final customersDirectoryProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/customers', queryParameters: {'limit': '1000'});
  return ((res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
      .cast<Map<String, dynamic>>();
});

/// Fetches a single customer's ledger, groups, and invoices from GET /customers/:id/ledger.
final customerLedgerProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, customerId) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/customers/$customerId/ledger');
  return res.data as Map<String, dynamic>;
});

/// Enterprise Customers Directory, Customer Groups & AR Ledger Payments screen.
class CustomersScreen extends ConsumerStatefulWidget {
  final int initialIndex;
  final bool frozenOnly;

  const CustomersScreen({super.key, this.initialIndex = 0, this.frozenOnly = false});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshAll([String? customerId]) {
    ref.invalidate(customersDirectoryProvider);
    if (customerId != null) {
      ref.invalidate(customerLedgerProvider(customerId));
    }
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

  Future<void> _openCreateCustomerDialog() async {
    final strings = ErpStrings.of(context);
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final creditCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Add Customer', 'إضافة'),
      maxWidth: 480,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpTextField(
              label: strings.t('Name', 'الاسم'),
              controller: nameCtrl,
              autofocus: true,
            ),
            const SizedBox(height: ErpSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Phone', 'الهاتف'),
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Credit Limit', 'حد الائتمان'),
                    controller: creditCtrl,
                    hintText: '0',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Notes', 'ملاحظات'),
              controller: notesCtrl,
              maxLines: 3,
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Save', 'حفظ'),
                  isLoading: saving,
                  onPressed: saving
                      ? null
                      : () async {
                          final trimmedName = nameCtrl.text.trim();
                          if (trimmedName.isEmpty) {
                            ErpToast.show(
                              context,
                              strings.t('Name is required', 'الاسم مطلوب'),
                              tone: ErpBadgeTone.warning,
                            );
                            return;
                          }
                          setModalState(() => saving = true);
                          try {
                            await ref.read(dioProvider).post('/customers', data: {
                              'name': trimmedName,
                              if (strings.isArabic) 'nameAr': trimmedName,
                              if (phoneCtrl.text.trim().isNotEmpty) 'phone': phoneCtrl.text.trim(),
                              if (creditCtrl.text.trim().isNotEmpty) 'creditLimit': creditCtrl.text.trim(),
                              if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
                            });
                            _refreshAll();
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            if (mounted) {
                              ErpToast.show(
                                context,
                                strings.t('Customer created', 'تم إنشاء العميل'),
                                tone: ErpBadgeTone.success,
                              );
                            }
                          } catch (e) {
                            if (ctx.mounted) setModalState(() => saving = false);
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

  Future<void> _openCustomerInspector(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final customerId = customer['id'].toString();
    final payCtrl = TextEditingController();

    await showErpSideDrawer<void>(
      context: context,
      title: customer['name']?.toString() ?? strings.t('Customer', 'العميل'),
      subtitle: strings.t(
        '${customer['code']} · Phone: ${customer['phone'] ?? '-'}',
        '${customer['code']} · الهاتف: ${customer['phone'] ?? '-'}',
      ),
      width: 480,
      builder: (drawerCtx) => Consumer(
        builder: (drawerCtx, drawerRef, _) {
          final ledgerAsync = drawerRef.watch(customerLedgerProvider(customerId));
          return ledgerAsync.when(
            loading: () => const ErpLoadingState(),
            error: (e, _) => ErpErrorState(
              title: strings.t('Ledger', 'كشف الحساب'),
              message: _errMsg(e),
              onRetry: () => drawerRef.invalidate(customerLedgerProvider(customerId)),
            ),
            data: (ledger) {
              final custObj = ledger['customer'] is Map
                  ? Map<String, dynamic>.from(ledger['customer'] as Map)
                  : ledger;
              final bal = double.tryParse((custObj['balance'] ?? '0').toString()) ?? 0;
              final limit = double.tryParse((custObj['creditLimit'] ?? '0').toString()) ?? 0;
              final txns = (ledger['transactions'] as List<dynamic>? ?? [])
                  .cast<Map<String, dynamic>>();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ErpKpiCard(
                    label: strings.t('Receivable Balance', 'رصيد الذمم المدينة'),
                    value: bal.toStringAsFixed(2),
                    icon: Icons.account_balance_wallet_outlined,
                    iconColor: bal > 0 ? ErpColors.warning : ErpColors.success,
                    subtitle: strings.t('Limit: ${limit.toStringAsFixed(2)}', 'الحد: ${limit.toStringAsFixed(2)}'),
                  ),
                  const SizedBox(height: ErpSpacing.sm),
                  ErpButton(
                    label: strings.t('Account Statement / Share PDF', 'كشف حساب / مشاركة PDF'),
                    icon: Icons.picture_as_pdf_outlined,
                    variant: ErpButtonVariant.secondary,
                    onPressed: () => showCustomerStatementDialog(
                      context: drawerCtx,
                      ref: drawerRef,
                      ledger: ledger,
                    ),
                  ),
                  const SizedBox(height: ErpSpacing.md),
                  Text(strings.t('Record Account Payment', 'تسجيل دفعة حساب'), style: ErpTypography.h3(drawerCtx)),
                  const SizedBox(height: ErpSpacing.xs),
                  Row(
                    children: [
                      Expanded(child: ErpTextField(controller: payCtrl, hintText: strings.t('Payment amount', 'مبلغ الدفعة'))),
                      const SizedBox(width: ErpSpacing.xs),
                      ErpButton(
                        label: strings.t('Collect', 'تحصيل'),
                        onPressed: () async {
                          if (payCtrl.text.trim().isEmpty) return;
                          try {
                            await ref.read(dioProvider).post(
                              '/customers/$customerId/payments',
                              data: {'amount': payCtrl.text.trim()},
                            );
                            payCtrl.clear();
                            _refreshAll(customerId);
                          } catch (e) {
                            if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: ErpSpacing.md),
                  Text(strings.t('Ledger Transactions (${txns.length})', 'حركات الحساب (${txns.length})'), style: ErpTypography.h3(drawerCtx)),
                  const SizedBox(height: ErpSpacing.xs),
                  if (txns.isEmpty)
                    Text(strings.t('No ledger entries yet.', 'لا توجد قيود في الحساب بعد.'), style: ErpTypography.caption(drawerCtx)),
                  for (final t in txns.take(15))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(t['type']?.toString() ?? '', style: ErpTypography.body(drawerCtx)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if ((t['notes']?.toString() ?? '').trim().isNotEmpty)
                            Text(t['notes'].toString()),
                          if ((t['notePhoto'] ?? t['attachmentUrl']) != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: NotePhotoPreviewButton(
                                photoDataUrl: (t['notePhoto'] ?? t['attachmentUrl']).toString(),
                              ),
                            ),
                        ],
                      ),
                      trailing: Text(
                        strings.t('${t['amount']} (Bal: ${t['balanceAfter']})', '${t['amount']} (الرصيد: ${t['balanceAfter']})'),
                        style: ErpTypography.tabular(drawerCtx),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openEditCustomerDialog(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final customerId = customer['id'].toString();
    final updated = await showErpDialog<bool>(
      context: context,
      title: strings.t('Edit Customer', 'تعديل العميل'),
      maxWidth: 480,
      builder: (_) => EditCustomerDialog(customer: customer),
    );
    if (updated != true || !mounted) return;
    _refreshAll(customerId);
    ErpToast.show(
      context,
      strings.t('Customer updated', 'تم تحديث العميل'),
      tone: ErpBadgeTone.success,
    );
  }

  Future<void> _toggleFreeze(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final customerId = customer['id'].toString();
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
      confirmLabel: frozen ? strings.t('Unfreeze', 'إلغاء التجميد') : strings.t('Freeze', 'تجميد'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: !frozen,
    );
    if (!confirmed || !mounted) return;
    try {
      await ref
          .read(dioProvider)
          .patch('/customers/$customerId/freeze', data: {'frozen': !frozen});
      _refreshAll(customerId);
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

  Future<void> _settleAccount(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final customerId = customer['id'].toString();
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
      await ref.read(dioProvider).post('/customers/$customerId/settle');
      _refreshAll(customerId);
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

  Future<void> _deleteCustomer(Map<String, dynamic> customer) async {
    final strings = ErpStrings.of(context);
    final customerId = customer['id'].toString();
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
      await ref.read(dioProvider).delete('/customers/$customerId');
      _refreshAll();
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

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final customersAsync = ref.watch(customersDirectoryProvider);
    final customers = customersAsync.valueOrNull ?? [];

    var debtorCount = 0;
    var frozenCount = 0;
    var totalReceivable = 0.0;
    for (final customer in customers) {
      final balance = double.tryParse((customer['balance'] ?? '0').toString()) ?? 0;
      if (balance > 0) debtorCount++;
      totalReceivable += balance;
      if (customer['isBalanceFrozen'] == true) frozenCount++;
    }
    final totalReceivableText =
        NumberFormat('#,##0', 'en').format(totalReceivable);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: widget.frozenOnly
                ? strings.t('Frozen Accounts', 'الحسابات المجمّدة')
                : strings.t('Customers & Receivables', 'العملاء والذمم المدينة'),
            subtitle: widget.frozenOnly
                ? strings.t(
                    'Accounts whose balances are frozen against any movement',
                    'حسابات تم تجميد رصيدها ومنع أي حركة عليه',
                  )
                : strings.t(
                    'Credit limits & immutable AR ledger statements',
                    'حدود الائتمان وكشوف حسابات الذمم المدينة',
                  ),
            trailing: widget.frozenOnly
                ? null
                : ErpButton(
                    label: strings.t('Add Customer', 'إضافة عميل'),
                    icon: Icons.person_add_outlined,
                    onPressed: _openCreateCustomerDialog,
                  ),
          ),
          if (!widget.frozenOnly) ...[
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
                        label: strings.t('Total Customers', 'إجمالي العملاء'),
                        value: '${customers.length}',
                        icon: Icons.people_outline,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: ErpKpiCard(
                        label: strings.t('Frozen Accounts', 'حسابات مجمّدة'),
                        value: '$frozenCount',
                        icon: Icons.lock_outline,
                        iconColor: ErpColors.danger,
                        onTap: () => context.go('/frozen-accounts'),
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: ErpKpiCard(
                        label: strings.t('Debtor Customers', 'عملاء مدينون'),
                        value: '$debtorCount',
                        icon: Icons.account_balance_wallet_outlined,
                        iconColor: ErpColors.warning,
                      ),
                    ),
                    SizedBox(
                      width: w,
                      child: ErpKpiCard(
                        label: strings.t('Total Receivables', 'إجمالي المديونية'),
                        value: strings.t(
                          '$totalReceivableText YER',
                          '$totalReceivableText ر.ي',
                        ),
                        icon: Icons.receipt_long_outlined,
                        iconColor: ErpColors.orange,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: ErpSpacing.md),
          customersAsync.when(
              loading: () => const ErpLoadingState(),
              error: (e, _) => ErpErrorState(
                title: strings.t('Customers', 'العملاء'),
                message: _errMsg(e),
                onRetry: () => ref.invalidate(customersDirectoryProvider),
              ),
              data: (rows) {
                final tableRows = widget.frozenOnly
                    ? rows.where((c) => c['isBalanceFrozen'] == true).toList()
                    : rows.where((c) => c['isBalanceFrozen'] != true).toList();
                return ErpDataTable<Map<String, dynamic>>(
                    rows: tableRows,
                    emptyTitle: widget.frozenOnly
                        ? strings.t('No frozen accounts', 'لا توجد حسابات مجمّدة')
                        : strings.t('No customers registered yet', 'لا يوجد عملاء مسجلون بعد'),
                  searchHint: strings.t('Search customer code, name, or phone...', 'ابحث برمز العميل أو الاسم أو الهاتف...'),
                  searchFilter: (c, q) =>
                      (c['name'] ?? '').toString().toLowerCase().contains(q) ||
                      (c['code'] ?? '').toString().toLowerCase().contains(q) ||
                      (c['phone'] ?? '').toString().toLowerCase().contains(q),
                  onRowTap: _openCustomerInspector,
                  columns: [
                    ErpColumn(
                      label: strings.t('CODE', 'الكود'),
                      cellBuilder: (c) => Text(c['code']?.toString() ?? '', style: ErpTypography.tabular(context)),
                    ),
                    ErpColumn(
                      label: strings.t('CUSTOMERS', 'العملاء'),
                      cellBuilder: (c) {
                        final frozen = c['isBalanceFrozen'] == true;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                c['name']?.toString() ?? '',
                                style: ErpTypography.h3(context),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (frozen) ...[
                              const SizedBox(width: 4),
                              Tooltip(
                                message: strings.t('Balance frozen', 'الرصيد مجمّد'),
                                child: const Icon(
                                  Icons.lock_outline,
                                  size: 15,
                                  color: ErpColors.warning,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    ErpColumn(
                      label: strings.t('PHONE', 'الهاتف'),
                      cellBuilder: (c) => Text(c['phone']?.toString() ?? '-', style: ErpTypography.tabular(context)),
                    ),
                    ErpColumn(
                      label: strings.t('CREDIT LIMIT', 'حد الائتمان'),
                      numeric: true,
                      cellBuilder: (c) => Text(
                        double.parse((c['creditLimit'] ?? '0').toString()).toStringAsFixed(2),
                        style: ErpTypography.tabular(context),
                      ),
                    ),
                    ErpColumn(
                      label: strings.t('BALANCE', 'الرصيد'),
                      numeric: true,
                      cellBuilder: (c) => Text(
                        double.parse((c['balance'] ?? '0').toString()).toStringAsFixed(2),
                        style: ErpTypography.tabular(context, weight: FontWeight.w600),
                      ),
                    ),
                    ErpColumn(
                      label: strings.t('ACTIONS', 'إجراءات'),
                      cellBuilder: (c) {
                        final frozen = c['isBalanceFrozen'] == true;
                        return PopupMenuButton<String>(
                          tooltip: strings.t('Actions', 'إجراءات'),
                          icon: const Icon(Icons.more_vert, size: 18),
                          onSelected: (action) {
                            switch (action) {
                              case 'ledger':
                                _openCustomerInspector(c);
                              case 'edit':
                                _openEditCustomerDialog(c);
                              case 'freeze':
                                _toggleFreeze(c);
                              case 'settle':
                                _settleAccount(c);
                              case 'delete':
                                _deleteCustomer(c);
                            }
                          },
                          itemBuilder: (menuCtx) => [
                            PopupMenuItem(
                              value: 'ledger',
                              child: _actionMenuItem(
                                menuCtx,
                                Icons.receipt_long_outlined,
                                strings.t('View Ledger', 'كشف حساب'),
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
                      },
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
