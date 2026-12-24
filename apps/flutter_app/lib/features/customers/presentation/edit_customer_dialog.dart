import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';

/// Modal form for editing a customer's profile. Submits a `PATCH /customers/:id`
/// and pops `true` on success so the caller can refresh its own data.
class EditCustomerDialog extends ConsumerStatefulWidget {
  final Map<String, dynamic> customer;

  const EditCustomerDialog({super.key, required this.customer});

  @override
  ConsumerState<EditCustomerDialog> createState() => _EditCustomerDialogState();
}

class _EditCustomerDialogState extends ConsumerState<EditCustomerDialog> {
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _creditCtrl;
  late final TextEditingController _notesCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _codeCtrl = TextEditingController(text: customer['code']?.toString() ?? '');
    _nameCtrl = TextEditingController(text: customer['name']?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: customer['phone']?.toString() ?? '');
    _creditCtrl = TextEditingController(
      text: (double.tryParse((customer['creditLimit'] ?? '0').toString()) ?? 0)
          .toStringAsFixed(2),
    );
    _notesCtrl = TextEditingController(
      text: (customer['notes'] ?? customer['address'])?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _creditCtrl.dispose();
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

  Future<void> _submit() async {
    final strings = ErpStrings.of(context);
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = strings.t('Name is required', 'الاسم مطلوب'));
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).patch('/customers/${widget.customer['id']}', data: {
        'code': _codeCtrl.text.trim(),
        'name': name,
        'phone': _phoneCtrl.text.trim(),
        'creditLimit':
            _creditCtrl.text.trim().isEmpty ? '0' : _creditCtrl.text.trim(),
        'notes': _notesCtrl.text.trim(),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: ErpTextField(
                key: const Key('edit-code'),
                label: strings.t('Code', 'الكود'),
                controller: _codeCtrl,
              ),
            ),
            const SizedBox(width: ErpSpacing.sm),
            Expanded(
              flex: 2,
              child: ErpTextField(
                key: const Key('edit-name'),
                label: strings.t('Name', 'الاسم'),
                controller: _nameCtrl,
                autofocus: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: ErpSpacing.sm),
        Row(
          children: [
            Expanded(
              child: ErpTextField(
                key: const Key('edit-phone'),
                label: strings.t('Phone', 'الهاتف'),
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
              ),
            ),
            const SizedBox(width: ErpSpacing.sm),
            Expanded(
              child: ErpTextField(
                key: const Key('edit-credit'),
                label: strings.t('Credit Limit', 'حد الائتمان'),
                controller: _creditCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: ErpSpacing.sm),
        ErpTextField(
          key: const Key('edit-notes'),
          label: strings.t('Notes', 'ملاحظات'),
          controller: _notesCtrl,
          maxLines: 3,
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
              key: const Key('edit-save'),
              label: strings.t('Save', 'حفظ'),
              isLoading: _saving,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ],
    );
  }
}
