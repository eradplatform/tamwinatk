import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'add_transaction_dialog.dart';
import 'customer_statement_dialog.dart';
import 'customer_transactions_screen.dart';
import 'customers_screen.dart';
import 'edit_customer_dialog.dart';

/// Full customer account profile: identifying details, account KPIs, and the
/// complete immutable ledger for a single customer.
class CustomerProfileScreen extends ConsumerWidget {
  final String customerId;

  const CustomerProfileScreen({super.key, required this.customerId});

  String _errMsg(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        final message = data['message'];
        return message is List ? message.join(', ') : message.toString();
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

  double _num(dynamic value) => double.tryParse((value ?? '0').toString()) ?? 0;

  String _fmtAmount(dynamic value) => _num(value).toStringAsFixed(2);

  String _typeLabel(String type, ErpStrings strings) {
    switch (type) {
      case 'SALE_CREDIT':
        return strings.t('Credit Sale', 'بيع آجل');
      case 'CUSTOMER_PAYMENT':
        return strings.t('Payment', 'سداد');
      case 'RETURN_CREDIT':
        return strings.t('Return Credit', 'مرتجع دائن');
      case 'CANCELLATION_REVERSAL':
        return strings.t('Cancellation Reversal', 'عكس إلغاء');
      case 'LOYALTY_EARN':
        return strings.t('Loyalty Earn', 'كسب نقاط');
      case 'LOYALTY_REDEEM':
        return strings.t('Loyalty Redeem', 'استبدال نقاط');
      default:
        return type;
    }
  }

  ErpBadgeTone _typeTone(String type) {
    switch (type) {
      case 'CUSTOMER_PAYMENT':
        return ErpBadgeTone.success;
      case 'SALE_CREDIT':
        return ErpBadgeTone.warning;
      case 'RETURN_CREDIT':
      case 'CANCELLATION_REVERSAL':
        return ErpBadgeTone.info;
      default:
        return ErpBadgeTone.neutral;
    }
  }

  String _referenceLabel(String refType, ErpStrings strings) {
    switch (refType) {
      case 'MANUAL_ENTRY':
        return strings.t('Manual entry', 'إدخال يدوي');
      case 'SALES_INVOICE':
        return strings.t('Sales invoice', 'فاتورة بيع');
      case 'SALES_RETURN':
        return strings.t('Sales return', 'مرتجع بيع');
      case 'ACCOUNT_SETTLEMENT':
        return strings.t('Settlement', 'تسوية حساب');
      case 'CUSTOMER_PAYMENT':
        return strings.t('Payment', 'سداد');
      default:
        return refType;
    }
  }

  Future<void> _openAddTransaction(BuildContext context, WidgetRef ref) async {
    final strings = ErpStrings.of(context);
    final added = await showErpDialog<bool>(
      context: context,
      title: strings.t('New Transaction', 'حركة جديدة'),
      subtitle: strings.t(
        'Record a payment or debt on this customer account',
        'تسجيل دفعة أو دين على حساب هذا العميل',
      ),
      maxWidth: 520,
      builder: (_) => AddTransactionDialog(initialCustomerId: customerId),
    );
    if (added != true) return;
    if (!context.mounted) return;
    ref.invalidate(customerLedgerProvider(customerId));
    ref.invalidate(customerTransactionSummaryProvider);
    ErpToast.show(
      context,
      strings.t('Transaction saved', 'تم حفظ الحركة'),
      tone: ErpBadgeTone.success,
    );
  }

  Future<void> _openEditCustomer(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> customer,
  ) async {
    final strings = ErpStrings.of(context);
    final updated = await showErpDialog<bool>(
      context: context,
      title: strings.t('Edit Customer', 'تعديل العميل'),
      maxWidth: 480,
      builder: (_) => EditCustomerDialog(customer: customer),
    );
    if (updated != true) return;
    if (!context.mounted) return;
    ref.invalidate(customerLedgerProvider(customerId));
    ref.invalidate(customerTransactionSummaryProvider);
    ref.invalidate(customersDirectoryProvider);
    ErpToast.show(
      context,
      strings.t('Customer updated', 'تم تحديث العميل'),
      tone: ErpBadgeTone.success,
    );
  }

  Future<void> _settleAccount(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> customer,
  ) async {
    final strings = ErpStrings.of(context);
    final balance = _num(customer['balance']);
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
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(dioProvider).post('/customers/$customerId/settle');
      ref.invalidate(customerLedgerProvider(customerId));
      ref.invalidate(customerTransactionSummaryProvider);
      ref.invalidate(customersDirectoryProvider);
      if (context.mounted) {
        ErpToast.show(
          context,
          strings.t('Account settled', 'تم تصفية الحساب'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
      }
    }
  }

  Future<void> _deleteCustomer(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> customer,
  ) async {
    final strings = ErpStrings.of(context);
    final name = (customer['name'] ?? '-').toString();
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Delete Customer', 'حذف العميل'),
      message: strings.t(
        'Delete $name? The account will be deactivated and hidden from the list, while its ledger is preserved.',
        'حذف $name؟ سيتم تعطيل الحساب وإخفاؤه من القائمة مع الحفاظ على كشف الحساب.',
      ),
      confirmLabel: strings.t('Delete', 'حذف'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(dioProvider).delete('/customers/$customerId');
      ref.invalidate(customersDirectoryProvider);
      ref.invalidate(customerTransactionSummaryProvider);
      if (!context.mounted) return;
      ErpToast.show(
        context,
        strings.t('Customer deleted', 'تم حذف العميل'),
        tone: ErpBadgeTone.success,
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/customer-transactions');
      }
    } catch (e) {
      if (context.mounted) {
        ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
      }
    }
  }

  /// Shows the full audit details of one ledger row in a modal.
  Future<void> _showEntryDetails(
    BuildContext context,
    Map<String, dynamic> entry,
  ) async {
    final strings = ErpStrings.of(context);
    final type = (entry['type'] ?? '').toString();
    final refType = (entry['referenceType'] ?? '').toString();
    final refId = (entry['referenceId'] ?? '').toString();
    final rows = <(String, String)>[
      (strings.t('Type', 'النوع'), _typeLabel(type, strings)),
      (strings.t('Amount', 'المبلغ'), _fmtAmount(entry['amount'])),
      (strings.t('Balance After', 'الرصيد بعد'), _fmtAmount(entry['balanceAfter'])),
      (strings.t('Loyalty Delta', 'تغير النقاط'), _fmtAmount(entry['loyaltyDelta'])),
      (
        strings.t('Reference', 'المرجع'),
        [
          refType.isEmpty ? '' : _referenceLabel(refType, strings),
          refId.isEmpty ? '' : refId,
        ].where((e) => e.isNotEmpty).join(' · '),
      ),
      (strings.t('Notes', 'ملاحظات'), (entry['notes'] ?? '-').toString()),
      (strings.t('Date', 'التاريخ'), _fmtDate(entry['createdAt']?.toString())),
      (strings.t('Created By', 'بواسطة'), (entry['createdBy'] ?? '-').toString()),
    ];
    await showErpDialog<void>(
      context: context,
      title: strings.t('Transaction Details', 'تفاصيل الحركة'),
      maxWidth: 480,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 130,
                    child: Text(
                      row.$1,
                      style: ErpTypography.caption(context),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2.isEmpty ? '-' : row.$2,
                      style: ErpTypography.body(context),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Reverses a manual ledger row by posting an opposite CANCELLATION_REVERSAL
  /// entry, keeping the original row for auditing.
  Future<void> _reverseEntry(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> entry,
  ) async {
    final strings = ErpStrings.of(context);
    final entryId = (entry['id'] ?? '').toString();
    final amount = _fmtAmount(entry['amount']);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Reverse Entry', 'عكس الحركة'),
      message: strings.t(
        'Post a reversing entry for $amount? The original row stays in the ledger for auditing.',
        'تسجيل حركة عكسية بمبلغ $amount؟ ستبقى الحركة الأصلية في كشف الحساب للمراجعة.',
      ),
      confirmLabel: strings.t('Reverse', 'عكس'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref
          .read(dioProvider)
          .delete('/customers/$customerId/transactions/$entryId');
      ref.invalidate(customerLedgerProvider(customerId));
      ref.invalidate(customerTransactionSummaryProvider);
      ref.invalidate(customersDirectoryProvider);
      if (!context.mounted) return;
      ErpToast.show(
        context,
        strings.t('Entry reversed', 'تم عكس الحركة'),
        tone: ErpBadgeTone.success,
      );
    } catch (e) {
      if (context.mounted) {
        ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
      }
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

  /// Per-ledger-row procedures: full details plus reversal of manual entries.
  Widget _ledgerActions(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> entry,
  ) {
    final strings = ErpStrings.of(context);
    final type = (entry['type'] ?? '').toString();
    final reversible = (entry['referenceType'] ?? '') == 'MANUAL_ENTRY' &&
        type != 'CANCELLATION_REVERSAL';
    return PopupMenuButton<String>(
      key: Key('ledger-actions-${entry['id']}'),
      tooltip: strings.t('Actions', 'إجراءات'),
      icon: const Icon(Icons.more_vert, size: 18),
      onSelected: (action) {
        switch (action) {
          case 'details':
            _showEntryDetails(context, entry);
          case 'reverse':
            _reverseEntry(context, ref, entry);
        }
      },
      itemBuilder: (menuCtx) => [
        PopupMenuItem(
          value: 'details',
          child: _actionMenuItem(
            menuCtx,
            Icons.info_outline,
            strings.t('Details', 'التفاصيل'),
          ),
        ),
        if (reversible)
          PopupMenuItem(
            value: 'reverse',
            child: _actionMenuItem(
              menuCtx,
              Icons.undo,
              strings.t('Reverse Entry', 'عكس الحركة'),
              color: ErpColors.danger,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final async = ref.watch(customerLedgerProvider(customerId));

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: async.when(
        loading: () => const ErpLoadingState(),
        error: (e, _) => ErpErrorState(
          title: strings.t('Customer Profile', 'ملف العميل'),
          message: _errMsg(e),
          onRetry: () => ref.invalidate(customerLedgerProvider(customerId)),
        ),
        data: (rawLedger) {
          final custObj = rawLedger['customer'] is Map
              ? Map<String, dynamic>.from(rawLedger['customer'] as Map)
              : rawLedger;
          final customer = <String, dynamic>{...custObj, 'transactions': rawLedger['transactions']};
          final name = (customer['name'] ?? '-').toString();
          final code = (customer['code'] ?? '').toString();
          final phone = (customer['phone'] ?? '').toString();
          final frozen = customer['isBalanceFrozen'] == true;
          final balance = _num(customer['balance']);
          final creditLimit = _num(customer['creditLimit']);
          final loyalty = _num(customer['loyaltyPoints']);
          final txns = (rawLedger['transactions'] as List<dynamic>? ?? [])
              .cast<Map<String, dynamic>>();
          final lastDate = txns.isEmpty ? null : txns.first['createdAt']?.toString();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ProfileHeader(
                name: name,
                code: code,
                phone: phone,
                frozen: frozen,
                onBack: () => context.pop(),
                onStatement: () => showCustomerStatementDialog(
                  context: context,
                  ref: ref,
                  ledger: customer,
                ),
                onAdd: () => _openAddTransaction(context, ref),
                onSettle: balance > 0
                    ? () => _settleAccount(context, ref, customer)
                    : null,
                onEdit: () => _openEditCustomer(context, ref, customer),
                onDelete: () => _deleteCustomer(context, ref, customer),
              ),
              const SizedBox(height: ErpSpacing.md),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 1100
                      ? 4
                      : constraints.maxWidth >= 720
                          ? 2
                          : 1;
                  final width =
                      (constraints.maxWidth - ErpSpacing.sm * (columns - 1)) / columns;
                  final cards = <Widget>[
                    ErpKpiCard(
                      label: strings.t('Receivable Balance', 'الرصيد المستحق'),
                      value: balance.toStringAsFixed(2),
                      icon: Icons.account_balance_wallet_outlined,
                      iconColor: balance > 0 ? ErpColors.warning : ErpColors.success,
                      subtitle: strings.t(
                        'Limit: ${creditLimit.toStringAsFixed(2)}',
                        'الحد: ${creditLimit.toStringAsFixed(2)}',
                      ),
                    ),
                    ErpKpiCard(
                      label: strings.t('Credit Limit', 'حد الائتمان'),
                      value: creditLimit.toStringAsFixed(2),
                      icon: Icons.speed_outlined,
                    ),
                    ErpKpiCard(
                      label: strings.t('Loyalty Points', 'نقاط الولاء'),
                      value: loyalty.toStringAsFixed(0),
                      icon: Icons.stars_outlined,
                      iconColor: ErpColors.info,
                    ),
                    ErpKpiCard(
                      label: strings.t('Transactions', 'عدد الحركات'),
                      value: txns.length.toString(),
                      icon: Icons.receipt_long_outlined,
                      subtitle: lastDate == null
                          ? strings.t('No movements yet', 'لا توجد حركات بعد')
                          : strings.t('Last: ${_fmtDate(lastDate)}', 'آخر حركة: ${_fmtDate(lastDate)}'),
                    ),
                  ];
                  return Wrap(
                    spacing: ErpSpacing.sm,
                    runSpacing: ErpSpacing.sm,
                    children: [
                      for (final card in cards) SizedBox(width: width, child: card),
                    ],
                  );
                },
              ),
              const SizedBox(height: ErpSpacing.md),
              ErpSectionHeader(
                title: strings.t('Account Ledger', 'كشف الحساب'),
                subtitle: strings.t(
                  'Every account movement recorded for this customer',
                  'جميع حركات الحساب المسجلة لهذا العميل',
                ),
                trailing: ErpButton(
                  label: strings.t('Share Statement PDF', 'مشاركة كشف الحساب PDF'),
                  icon: Icons.share_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => showCustomerStatementDialog(
                    context: context,
                    ref: ref,
                    ledger: customer,
                  ),
                ),
              ),
              const SizedBox(height: ErpSpacing.sm),
              Expanded(
                child: SingleChildScrollView(
                  child: ErpDataTable<Map<String, dynamic>>(
                    rows: txns,
                    rowsPerPage: 10,
                    emptyTitle: strings.t('No ledger entries yet', 'لا توجد قيود في الحساب بعد'),
                    columns: [
                      ErpColumn(
                        label: strings.t('DATE', 'التاريخ'),
                        cellBuilder: (r) => Text(
                          _fmtDate(r['createdAt']?.toString()),
                          style: ErpTypography.tabular(context),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('TYPE', 'النوع'),
                        cellBuilder: (r) {
                          final type = (r['type'] ?? '').toString();
                          return ErpBadge(label: _typeLabel(type, strings), tone: _typeTone(type));
                        },
                      ),
                      ErpColumn(
                        label: strings.t('AMOUNT', 'المبلغ'),
                        numeric: true,
                        cellBuilder: (r) {
                          final amount = _num(r['amount']);
                          final color = amount < 0
                              ? ErpColors.success
                              : (amount > 0 ? ErpColors.warning : null);
                          return Text(
                            _fmtAmount(r['amount']),
                            style: ErpTypography.tabular(context, weight: FontWeight.w600)
                                .copyWith(color: color),
                          );
                        },
                      ),
                      ErpColumn(
                        label: strings.t('BALANCE AFTER', 'الرصيد بعد'),
                        numeric: true,
                        cellBuilder: (r) => Text(
                          _fmtAmount(r['balanceAfter']),
                          style: ErpTypography.tabular(context, weight: FontWeight.w600),
                        ),
                      ),
                      ErpColumn(
                        label: strings.t('REFERENCE', 'المرجع'),
                        cellBuilder: (r) {
                          final refType = (r['referenceType'] ?? '').toString();
                          final refId = (r['referenceId'] ?? '').toString();
                          final text = [
                            refType.isEmpty ? '' : _referenceLabel(refType, strings),
                            refId.isEmpty
                                ? ''
                                : refId.substring(0, refId.length > 8 ? 8 : refId.length),
                          ].where((e) => e.isNotEmpty).join(' · ');
                          return Text(text.isEmpty ? '-' : text,
                              style: ErpTypography.caption(context));
                        },
                      ),
                      ErpColumn(
                        label: strings.t('NOTES', 'ملاحظات'),
                        cellBuilder: (r) {
                          final note = (r['notes'] ?? '').toString().trim();
                          final photo = (r['notePhoto'] ?? r['attachmentUrl'])?.toString();
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (note.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    note,
                                    style: ErpTypography.body(context),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )
                              else if (photo == null || photo.isEmpty)
                                Text('-', style: ErpTypography.body(context)),
                              if (photo != null && photo.isNotEmpty) ...[
                                if (note.isNotEmpty) const SizedBox(width: 6),
                                NotePhotoPreviewButton(photoDataUrl: photo),
                              ],
                            ],
                          );
                        },
                      ),
                      ErpColumn(
                        label: strings.t('ACTIONS', 'إجراءات'),
                        cellBuilder: (r) => _ledgerActions(context, ref, r),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Responsive profile header with identity block, status, and primary action.
class _ProfileHeader extends StatelessWidget {
  final String name;
  final String code;
  final String phone;
  final bool frozen;
  final VoidCallback onBack;
  final VoidCallback onStatement;
  final VoidCallback onAdd;
  final VoidCallback? onSettle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProfileHeader({
    required this.name,
    required this.code,
    required this.phone,
    required this.frozen,
    required this.onBack,
    required this.onStatement,
    required this.onAdd,
    this.onSettle,
    required this.onEdit,
    required this.onDelete,
  });

  Widget _menuRow(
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
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first;
    final identity = Row(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: ErpColors.primaryOf(context).withValues(alpha: 0.12),
          child: Text(
            initial,
            style: ErpTypography.h2(context).copyWith(color: ErpColors.primaryOf(context)),
          ),
        ),
        const SizedBox(width: ErpSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: ErpTypography.h2(context), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text(
                [code, if (phone.isNotEmpty) phone].where((e) => e.isNotEmpty).join(' · '),
                style: ErpTypography.caption(context),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
    final status = frozen
        ? ErpBadge(
            label: strings.t('Frozen', 'مجمّد'),
            tone: ErpBadgeTone.danger,
            icon: Icons.ac_unit,
          )
        : null;
    final statementButton = ErpButton(
      label: strings.t('Statement', 'كشف حساب'),
      icon: Icons.receipt_long_outlined,
      variant: ErpButtonVariant.secondary,
      onPressed: onStatement,
    );
    final addButton = ErpButton(
      label: strings.t('Add Transaction', 'إضافة حركة'),
      icon: Icons.add,
      onPressed: onAdd,
    );
    final actionsButton = PopupMenuButton<String>(
      key: const Key('profile-actions'),
      tooltip: strings.t('Actions', 'إجراءات'),
      icon: const Icon(Icons.more_vert, size: 18),
      onSelected: (action) {
        switch (action) {
          case 'settle':
            onSettle?.call();
          case 'edit':
            onEdit();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder: (menuCtx) => [
        if (onSettle != null)
          PopupMenuItem(
            value: 'settle',
            child: _menuRow(
              menuCtx,
              Icons.price_check_outlined,
              strings.t('Settle Account', 'تصفية الحساب'),
              color: ErpColors.success,
            ),
          ),
        PopupMenuItem(
          value: 'edit',
          child: _menuRow(
            menuCtx,
            Icons.edit_outlined,
            strings.t('Edit', 'تعديل'),
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: _menuRow(
            menuCtx,
            Icons.delete_outline,
            strings.t('Delete', 'حذف'),
            color: ErpColors.danger,
          ),
        ),
      ],
    );

    return ErpCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final backButton = IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: strings.t('Back', 'رجوع'),
            onPressed: onBack,
          );
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    backButton,
                    const SizedBox(width: ErpSpacing.xs),
                    Expanded(child: identity),
                  ],
                ),
                const SizedBox(height: ErpSpacing.sm),
                Wrap(
                  spacing: ErpSpacing.xs,
                  runSpacing: ErpSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (status != null) status,
                    statementButton,
                    addButton,
                    actionsButton,
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              backButton,
              const SizedBox(width: ErpSpacing.xs),
              Expanded(child: identity),
              if (status != null) ...[
                status,
                const SizedBox(width: ErpSpacing.sm),
              ],
              statementButton,
              const SizedBox(width: ErpSpacing.xs),
              addButton,
              const SizedBox(width: ErpSpacing.xs),
              actionsButton,
            ],
          );
        },
      ),
    );
  }
}
