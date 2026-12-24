import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import 'customers_screen.dart';

/// Modal form for posting a manual customer account ledger entry. When
/// [initialCustomerId] is supplied the matching account is preselected.
class AddTransactionDialog extends ConsumerStatefulWidget {
  final String? initialCustomerId;

  const AddTransactionDialog({super.key, this.initialCustomerId});

  @override
  ConsumerState<AddTransactionDialog> createState() => _AddTransactionDialogState();
}

class _AddTransactionDialogState extends ConsumerState<AddTransactionDialog> {
  String _type = 'CUSTOMER_PAYMENT';
  String? _customerId;
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _photoDataUrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _customerId = widget.initialCustomerId;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _errMsg(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final message = data['message'];
        return message is List ? message.join(', ') : message.toString();
      }
      return error.message ?? error.toString();
    }
    return error.toString();
  }

  Map<String, dynamic>? _findCustomer(List<Map<String, dynamic>> customers) {
    for (final customer in customers) {
      if (customer['id']?.toString() == _customerId) return customer;
    }
    return null;
  }

  double _parse(String value) => double.tryParse(value.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _submit(List<Map<String, dynamic>> customers) async {
    final strings = ErpStrings.of(context);
    final customer = _findCustomer(customers);
    final amount = _parse(_amountCtrl.text);

    if (customer == null) {
      setState(() => _error = strings.t('Select a customer', 'اختر عميلاً'));
      return;
    }
    if (amount <= 0) {
      setState(() => _error = strings.t('Enter a valid amount', 'أدخل مبلغاً صحيحاً'));
      return;
    }
    final balance = _parse((customer['balance'] ?? '0').toString());
    if (_type == 'CUSTOMER_PAYMENT' && amount > balance) {
      setState(() => _error = strings.t(
        'Amount exceeds the outstanding balance (${balance.toStringAsFixed(2)})',
        'المبلغ أكبر من الرصيد المستحق (${balance.toStringAsFixed(2)})',
      ));
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post('/customers/transactions', data: {
        'customerId': customer['id'].toString(),
        'type': _type,
        'amount': amount.toStringAsFixed(4),
        if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
        if (_photoDataUrl != null) 'notePhoto': _photoDataUrl,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _errMsg(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final customersAsync = ref.watch(customersDirectoryProvider);

    return customersAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Text(
        _errMsg(error),
        style: ErpTypography.body(context).copyWith(color: Theme.of(context).colorScheme.error),
      ),
      data: (rawCustomers) {
        // Frozen accounts reject balance movements, so keep them out of the picker.
        final customers = rawCustomers
            .where((customer) => customer['isBalanceFrozen'] != true)
            .toList()
          ..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
        final selected = _findCustomer(customers);
        final balance = _parse((selected?['balance'] ?? '0').toString());
        final amount = _parse(_amountCtrl.text);
        final projected = _type == 'SALE_CREDIT' ? balance + amount : balance - amount;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpDropdown<String>(
              key: const Key('tx-customer'),
              label: strings.t('Customer', 'العميل'),
              value: selected == null ? null : _customerId,
              hint: strings.t('Select a customer', 'اختر عميلاً'),
              items: [
                for (final customer in customers)
                  DropdownMenuItem(
                    value: customer['id'].toString(),
                    child: Text(
                      '${customer['name'] ?? '-'} · ${customer['code'] ?? ''}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _saving ? null : (value) => setState(() => _customerId = value),
            ),
            const SizedBox(height: ErpSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ErpButton(
                    key: const Key('tx-payment'),
                    label: strings.t('Record Payment', 'تسجيل دفعة'),
                    icon: Icons.south_west,
                    variant: _type == 'CUSTOMER_PAYMENT'
                        ? ErpButtonVariant.primary
                        : ErpButtonVariant.secondary,
                    onPressed: _saving
                        ? null
                        : () => setState(() => _type = 'CUSTOMER_PAYMENT'),
                  ),
                ),
                const SizedBox(width: ErpSpacing.xs),
                Expanded(
                  child: ErpButton(
                    key: const Key('tx-debt'),
                    label: strings.t('Record Debt', 'تسجيل دين'),
                    icon: Icons.north_east,
                    variant: _type == 'SALE_CREDIT'
                        ? ErpButtonVariant.primary
                        : ErpButtonVariant.secondary,
                    onPressed: _saving
                        ? null
                        : () => setState(() => _type = 'SALE_CREDIT'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              key: const Key('tx-amount'),
              label: strings.t('Amount', 'المبلغ'),
              controller: _amountCtrl,
              hintText: '0.00',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
            ),
            if (selected != null) ...[
              const SizedBox(height: ErpSpacing.xs),
              Text(
                '${strings.t('Current balance', 'الرصيد الحالي')}: ${balance.toStringAsFixed(2)}',
                style: ErpTypography.caption(context),
              ),
              Text(
                '${strings.t('After this entry', 'بعد الحركة')}: ${projected.toStringAsFixed(2)}',
                style: ErpTypography.caption(context).copyWith(
                  fontWeight: FontWeight.w700,
                  color: projected < 0 ? Theme.of(context).colorScheme.error : null,
                ),
              ),
            ],
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              key: const Key('tx-notes'),
              label: strings.t('Notes (optional)', 'ملاحظات (اختياري)'),
              controller: _notesCtrl,
              maxLines: 2,
            ),
            const SizedBox(height: ErpSpacing.xs),
            NotePhotoAttachmentField(
              photoDataUrl: _photoDataUrl,
              enabled: !_saving,
              onChanged: (v) => setState(() => _photoDataUrl = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              Text(
                _error!,
                style: ErpTypography.caption(context).copyWith(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Save', 'حفظ'),
                  isLoading: _saving,
                  onPressed: _saving ? null : () => _submit(customers),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
