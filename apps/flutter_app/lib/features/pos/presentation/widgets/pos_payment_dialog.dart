import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/erp_strings.dart';
import '../../../../core/network/dio_client.dart';
import '../../../customers/presentation/customers_screen.dart';

/// Result returned when the cashier confirms payment inside [PosPaymentDialog].
class PosPaymentDialogResult {
  final String method; // CASH, CARD, WALLET, CREDIT
  final Decimal amount;
  final String? referenceNo;
  final String? customerId;
  final String? customerName;
  final String? notes;
  final DateTime? dueDate;

  const PosPaymentDialogResult({
    required this.method,
    required this.amount,
    this.referenceNo,
    this.customerId,
    this.customerName,
    this.notes,
    this.dueDate,
  });
}

/// Opens the advanced multi-method POS payment selection dialog.
Future<PosPaymentDialogResult?> showPosPaymentDialog(
  BuildContext context, {
  required Decimal amountDue,
  String initialMethod = 'CARD',
  String? initialCustomerId,
  String? initialCustomerName,
}) {
  return showDialog<PosPaymentDialogResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PosPaymentDialog(
      amountDue: amountDue,
      initialMethod: initialMethod,
      initialCustomerId: initialCustomerId,
      initialCustomerName: initialCustomerName,
    ),
  );
}

class PosPaymentDialog extends ConsumerStatefulWidget {
  final Decimal amountDue;
  final String initialMethod;
  final String? initialCustomerId;
  final String? initialCustomerName;

  const PosPaymentDialog({
    super.key,
    required this.amountDue,
    this.initialMethod = 'CARD',
    this.initialCustomerId,
    this.initialCustomerName,
  });

  @override
  ConsumerState<PosPaymentDialog> createState() => _PosPaymentDialogState();
}

class _PosPaymentDialogState extends ConsumerState<PosPaymentDialog> {
  late String _method;
  late final TextEditingController _cashReceivedCtrl;
  final _cardRefCtrl = TextEditingController();
  final _walletRefCtrl = TextEditingController();
  final _customerSearchCtrl = TextEditingController();
  final _creditNotesCtrl = TextEditingController();

  // Quick-add customer controllers
  bool _showAddCustomer = false;
  bool _creatingCustomer = false;
  final _newNameCtrl = TextEditingController();
  final _newPhoneCtrl = TextEditingController();
  final _newLimitCtrl = TextEditingController();
  final _newNotesCtrl = TextEditingController();

  String _cardType = 'MADA';
  String _walletProvider = 'STC Pay';
  String _customerQuery = '';
  Map<String, dynamic>? _selectedCustomer;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _method = widget.initialMethod;
    _cashReceivedCtrl = TextEditingController(
      text: widget.amountDue.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _cashReceivedCtrl.dispose();
    _cardRefCtrl.dispose();
    _walletRefCtrl.dispose();
    _customerSearchCtrl.dispose();
    _creditNotesCtrl.dispose();
    _newNameCtrl.dispose();
    _newPhoneCtrl.dispose();
    _newLimitCtrl.dispose();
    _newNotesCtrl.dispose();
    super.dispose();
  }

  Decimal get _cashReceived =>
      Decimal.tryParse(_cashReceivedCtrl.text.trim()) ?? Decimal.zero;

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    return double.tryParse(value.toString()) ?? 0;
  }

  Future<void> _createNewCustomer(ErpStrings strings) async {
    final name = _newNameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() {
        _errorText = strings.t('Please enter customer name', 'يرجى إدخال اسم العميل');
      });
      return;
    }
    setState(() {
      _creatingCustomer = true;
      _errorText = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final limitText = _newLimitCtrl.text.trim();
      final res = await dio.post('/customers', data: {
        'name': name,
        if (_newPhoneCtrl.text.trim().isNotEmpty) 'phone': _newPhoneCtrl.text.trim(),
        if (limitText.isNotEmpty) 'creditLimit': limitText,
        if (_newNotesCtrl.text.trim().isNotEmpty) 'notes': _newNotesCtrl.text.trim(),
      });
      final created = res.data as Map<String, dynamic>;
      ref.invalidate(customersDirectoryProvider);
      if (!mounted) return;
      setState(() {
        _selectedCustomer = created;
        _showAddCustomer = false;
        _creatingCustomer = false;
        _newNameCtrl.clear();
        _newPhoneCtrl.clear();
        _newLimitCtrl.clear();
        _newNotesCtrl.clear();
      });
    } on DioException catch (e) {
      final msg = (e.response?.data is Map && e.response?.data['message'] != null)
          ? e.response!.data['message'].toString()
          : (e.message ?? strings.t('Failed to create customer', 'تعذر إنشاء العميل'));
      if (!mounted) return;
      setState(() {
        _creatingCustomer = false;
        _errorText = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creatingCustomer = false;
        _errorText = e.toString();
      });
    }
  }

  void _confirm(ErpStrings strings) {
    setState(() => _errorText = null);

    if (_method == 'CASH') {
      final received = _cashReceived;
      if (received < widget.amountDue) {
        setState(() {
          _errorText = strings.t(
            'Received amount must be at least ${widget.amountDue.toStringAsFixed(2)}',
            'المبلغ المستلم يجب أن يكون ${widget.amountDue.toStringAsFixed(2)} على الأقل',
          );
        });
        return;
      }
      Navigator.of(context).pop(
        PosPaymentDialogResult(
          method: 'CASH',
          amount: received,
        ),
      );
      return;
    }

    if (_method == 'CARD') {
      final refText = _cardRefCtrl.text.trim();
      final combinedRef = refText.isEmpty ? _cardType : '$_cardType: $refText';
      Navigator.of(context).pop(
        PosPaymentDialogResult(
          method: 'CARD',
          amount: widget.amountDue,
          referenceNo: combinedRef,
        ),
      );
      return;
    }

    if (_method == 'WALLET') {
      final refText = _walletRefCtrl.text.trim();
      final combinedRef =
          refText.isEmpty ? _walletProvider : '$_walletProvider: $refText';
      Navigator.of(context).pop(
        PosPaymentDialogResult(
          method: 'WALLET',
          amount: widget.amountDue,
          referenceNo: combinedRef,
        ),
      );
      return;
    }

    if (_method == 'CREDIT') {
      final c = _selectedCustomer;
      if (c == null) {
        setState(() {
          _errorText = strings.t(
            'Please select a customer for credit payment',
            'يجب اختيار عميل لإتمام الدفع الآجل',
          );
        });
        return;
      }
      final frozen = c['isFrozen'] == true || c['isBalanceFrozen'] == true;
      if (frozen) {
        setState(() {
          _errorText = strings.t(
            'Customer account is frozen',
            'حساب هذا العميل مجمد ولا يمكن البيع له بالآجل',
          );
        });
        return;
      }
      final prevBal = _toDouble(c['currentBalance']);
      final creditLimit = _toDouble(c['creditLimit']);
      final invoiceAmt = _toDouble(widget.amountDue.toStringAsFixed(2));
      final newBal = prevBal + invoiceAmt;
      if (creditLimit > 0 && newBal > creditLimit) {
        setState(() {
          _errorText = strings.t(
            'Credit limit exceeded (Limit: ${creditLimit.toStringAsFixed(2)}, New Balance: ${newBal.toStringAsFixed(2)})',
            'تجاوز حد الائتمان المسموح (الحد: ${creditLimit.toStringAsFixed(2)}، الرصيد الجديد: ${newBal.toStringAsFixed(2)})',
          );
        });
        return;
      }
      Navigator.of(context).pop(
        PosPaymentDialogResult(
          method: 'CREDIT',
          amount: widget.amountDue,
          customerId: c['id']?.toString(),
          customerName: c['name']?.toString(),
          notes: _creditNotesCtrl.text.trim().isEmpty
              ? null
              : _creditNotesCtrl.text.trim(),
          dueDate: _dueDate,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final primary = ErpColors.primaryOf(context);
    final screen = MediaQuery.sizeOf(context);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ErpRadius.cardOf(context)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: screen.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.08),
                border: Border(bottom: BorderSide(color: ErpColors.border(context))),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(ErpRadius.cardOf(context)),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.payments_rounded, color: primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.t('Select Payment Method', 'اختيار طريقة الدفع'),
                          style: ErpTypography.h2(context),
                        ),
                        Text(
                          '${strings.t('Amount Due', 'المبلغ المستحق')}: ${widget.amountDue.toStringAsFixed(2)}',
                          style: ErpTypography.caption(context).copyWith(
                            color: primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Scrollable Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 4 Payment Method Selector Tiles
                    GridView.count(
                      crossAxisCount: screen.width < 460 ? 2 : 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: screen.width < 460 ? 2.4 : 1.75,
                      children: [
                        _MethodTile(
                          icon: Icons.payments_outlined,
                          label: strings.t('Cash', 'دفع نقدي'),
                          selected: _method == 'CASH',
                          onTap: () => setState(() {
                            _method = 'CASH';
                            _errorText = null;
                          }),
                        ),
                        _MethodTile(
                          icon: Icons.credit_card_rounded,
                          label: strings.t('Card', 'بطاقة / شبكة'),
                          selected: _method == 'CARD',
                          onTap: () => setState(() {
                            _method = 'CARD';
                            _errorText = null;
                          }),
                        ),
                        _MethodTile(
                          icon: Icons.account_balance_wallet_outlined,
                          label: strings.t('Wallet', 'محفظة إلكترونية'),
                          selected: _method == 'WALLET',
                          onTap: () => setState(() {
                            _method = 'WALLET';
                            _errorText = null;
                          }),
                        ),
                        _MethodTile(
                          icon: Icons.receipt_long_outlined,
                          label: strings.t('Credit', 'دفع آجل'),
                          selected: _method == 'CREDIT',
                          onTap: () => setState(() {
                            _method = 'CREDIT';
                            _errorText = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (_method == 'CASH') _buildCashSection(strings, primary),
                    if (_method == 'CARD') _buildCardSection(strings, primary),
                    if (_method == 'WALLET') _buildWalletSection(strings, primary),
                    if (_method == 'CREDIT') _buildCreditSection(strings, primary),

                    if (_errorText != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: ErpColors.danger.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: ErpColors.danger.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: ErpColors.danger, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorText!,
                                style: ErpTypography.caption(context).copyWith(
                                  color: ErpColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Footer Actions
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: ErpColors.border(context))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(strings.t('Cancel', 'إلغاء')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () => _confirm(strings),
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: Text(
                        _method == 'CREDIT'
                            ? strings.t('Confirm Credit Sale', 'تأكيد البيع الآجل')
                            : strings.t('Confirm Payment', 'تأكيد الدفع وإتمام البيع'),
                      ),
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

  Widget _buildCashSection(ErpStrings strings, Color primary) {
    final received = _cashReceived;
    final change = received > widget.amountDue
        ? received - widget.amountDue
        : Decimal.zero;
    final remaining = widget.amountDue > received
        ? widget.amountDue - received
        : Decimal.zero;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _cashReceivedCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: strings.t('Received Amount', 'المبلغ المستلم'),
            prefixIcon: const Icon(Icons.payments_outlined),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              label: Text(strings.t('Exact', 'المبلغ كامل')),
              onPressed: () => setState(() {
                _cashReceivedCtrl.text = widget.amountDue.toStringAsFixed(2);
              }),
            ),
            for (final amt in ['50', '100', '200', '500'])
              ActionChip(
                label: Text(amt),
                onPressed: () => setState(() {
                  _cashReceivedCtrl.text = amt;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ErpColors.border(context)),
          ),
          child: Column(
            children: [
              _kvRow(
                strings.t('Amount Due', 'المبلغ المستحق'),
                widget.amountDue.toStringAsFixed(2),
              ),
              const SizedBox(height: 4),
              _kvRow(
                remaining > Decimal.zero
                    ? strings.t('Remaining Due', 'المتبقي')
                    : strings.t('Change Due', 'الباقي للعميل'),
                (remaining > Decimal.zero ? remaining : change).toStringAsFixed(2),
                highlight: true,
                color: remaining > Decimal.zero ? ErpColors.danger : primary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCardSection(ErpStrings strings, Color primary) {
    final types = [
      ('MADA', strings.t('Mada', 'مدى')),
      ('VISA', strings.t('Visa', 'فيزا')),
      ('MASTERCARD', strings.t('Mastercard', 'ماستركارد')),
      ('EXTERNAL_POS', strings.t('External POS', 'نقطة بيع خارجية')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.t('Card / Terminal Type', 'نوع البطاقة / الجهاز'),
          style: ErpTypography.caption(context).copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (code, label) in types)
              ChoiceChip(
                label: Text(label),
                selected: _cardType == code,
                onSelected: (_) => setState(() => _cardType = code),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cardRefCtrl,
          decoration: InputDecoration(
            labelText: strings.t(
              'Approval / Reference Number (Optional)',
              'رقم المرجع / الموافقة (اختياري)',
            ),
            prefixIcon: const Icon(Icons.tag_rounded),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          strings.t(
            'Note: Records payment confirmed on your physical card terminal.',
            'ملاحظة: يتم تسجيل العملية بعد التأكيد على جهاز الشبكة الخارجي.',
          ),
          style: ErpTypography.caption(context),
        ),
      ],
    );
  }

  Widget _buildWalletSection(ErpStrings strings, Color primary) {
    final wallets = [
      'STC Pay',
      'Apple Pay',
      strings.t('Jawali', 'جوالي'),
      strings.t('OneCash', 'ون كاش'),
      strings.t('Kuraimi', 'كريمي'),
      strings.t('Other', 'أخرى'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          strings.t('Wallet Provider', 'مزود المحفظة الإلكترونية'),
          style: ErpTypography.caption(context).copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in wallets)
              ChoiceChip(
                label: Text(w),
                selected: _walletProvider == w,
                onSelected: (_) => setState(() => _walletProvider = w),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _walletRefCtrl,
          decoration: InputDecoration(
            labelText: strings.t(
              'Transaction Reference Number (Optional)',
              'رقم الحوالة / المرجع (اختياري)',
            ),
            prefixIcon: const Icon(Icons.confirmation_number_outlined),
            suffixIcon: VoiceMicButton(controller: _walletRefCtrl),
          ),
        ),
      ],
    );
  }

  Widget _buildCreditSection(ErpStrings strings, Color primary) {
    final asyncCustomers = ref.watch(customersDirectoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search & Add New Customer Row
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customerSearchCtrl,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: strings.t(
                    'Search customer by name or phone...',
                    'ابحث عن العميل بالاسم أو الهاتف...',
                  ),
                  suffixIcon: VoiceMicButton(
                    controller: _customerSearchCtrl,
                    onTextRecognized: (v) => setState(() => _customerQuery = v.trim().toLowerCase()),
                  ),
                ),
                onChanged: (v) => setState(() => _customerQuery = v.trim().toLowerCase()),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _showAddCustomer = !_showAddCustomer;
                _errorText = null;
              }),
              icon: Icon(
                _showAddCustomer ? Icons.close_rounded : Icons.person_add_alt_1_rounded,
                size: 18,
              ),
              label: Text(
                _showAddCustomer
                    ? strings.t('Close', 'إغلاق')
                    : strings.t('New', 'عميل جديد'),
              ),
            ),
          ],
        ),

        // Inline Add New Customer Form
        if (_showAddCustomer) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  strings.t('Add New Customer', 'إضافة عميل جديد'),
                  style: ErpTypography.body(context).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _newNameCtrl,
                  decoration: InputDecoration(
                    labelText: strings.t('Customer Name *', 'اسم العميل *'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: strings.t('Phone', 'الهاتف'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _newLimitCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: strings.t('Credit Limit', 'حد الائتمان'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.icon(
                    onPressed: _creatingCustomer ? null : () => _createNewCustomer(strings),
                    icon: _creatingCustomer
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined, size: 16),
                    label: Text(strings.t('Save & Select', 'حفظ واختيار العميل')),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 10),

        // Customer List
        Container(
          constraints: const BoxConstraints(maxHeight: 190),
          decoration: BoxDecoration(
            border: Border.all(color: ErpColors.border(context)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: asyncCustomers.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                strings.t('Unable to load customers: $err', 'تعذر تحميل العملاء: $err'),
                style: ErpTypography.caption(context),
              ),
            ),
            data: (customers) {
              // Pre-select initialCustomerId once if passed
              if (_selectedCustomer == null && widget.initialCustomerId != null) {
                final match = customers
                    .where((c) => c['id']?.toString() == widget.initialCustomerId)
                    .firstOrNull;
                if (match != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _selectedCustomer == null) {
                      setState(() => _selectedCustomer = match);
                    }
                  });
                }
              }

              final filtered = customers.where((c) {
                if (_customerQuery.isEmpty) return true;
                final name = (c['name'] ?? '').toString().toLowerCase();
                final phone = (c['phone'] ?? '').toString().toLowerCase();
                final code = (c['code'] ?? '').toString().toLowerCase();
                return name.contains(_customerQuery) ||
                    phone.contains(_customerQuery) ||
                    code.contains(_customerQuery);
              }).toList();

              if (filtered.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: Text(
                      strings.t('No matching customers found', 'لا يوجد عملاء مطابقون'),
                      style: ErpTypography.caption(context),
                    ),
                  ),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                itemCount: filtered.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: ErpColors.border(context)),
                itemBuilder: (_, idx) {
                  final c = filtered[idx];
                  final isSelected = _selectedCustomer?['id'] == c['id'];
                  final frozen = c['isFrozen'] == true || c['isBalanceFrozen'] == true;
                  final name = (c['name'] ?? '').toString();
                  final phone = (c['phone'] ?? '').toString();
                  final balance = _toDouble(c['currentBalance']);
                  final limit = _toDouble(c['creditLimit']);

                  return ListTile(
                    dense: true,
                    selected: isSelected,
                    selectedTileColor: primary.withValues(alpha: 0.10),
                    leading: Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : (frozen ? Icons.ac_unit_rounded : Icons.person_outline),
                      color: frozen
                          ? ErpColors.danger
                          : (isSelected ? primary : ErpColors.textMuted(context)),
                    ),
                    title: Text(
                      name,
                      style: ErpTypography.body(context).copyWith(fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        if (phone.isNotEmpty) phone,
                        '${strings.t('Balance', 'الرصيد')}: ${balance.toStringAsFixed(2)}',
                        if (limit > 0)
                          '${strings.t('Available', 'المتاح')}: ${(limit - balance).toStringAsFixed(2)}',
                        if (frozen) strings.t('Frozen', 'مجمد'),
                      ].join(' • '),
                      style: ErpTypography.caption(context),
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => setState(() {
                      _selectedCustomer = c;
                      _errorText = null;
                    }),
                  );
                },
              );
            },
          ),
        ),

        // Selected Customer Financial Preview
        if (_selectedCustomer != null) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (_) {
              final c = _selectedCustomer!;
              final prevBal = _toDouble(c['currentBalance']);
              final invoiceAmt = _toDouble(widget.amountDue.toStringAsFixed(2));
              final newBal = prevBal + invoiceAmt;
              final limit = _toDouble(c['creditLimit']);
              final overLimit = limit > 0 && newBal > limit;

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (overLimit ? ErpColors.danger : primary).withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (overLimit ? ErpColors.danger : primary).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  children: [
                    _kvRow(strings.t('Customer', 'اسم العميل'), (c['name'] ?? '').toString()),
                    const SizedBox(height: 4),
                    _kvRow(
                      strings.t('Previous Balance', 'الرصيد السابق'),
                      prevBal.toStringAsFixed(2),
                    ),
                    const SizedBox(height: 4),
                    _kvRow(
                      strings.t('Current Invoice', 'قيمة الفاتورة الحالية'),
                      invoiceAmt.toStringAsFixed(2),
                    ),
                    const Divider(height: 12),
                    _kvRow(
                      strings.t('New Balance', 'الرصيد الجديد'),
                      newBal.toStringAsFixed(2),
                      highlight: true,
                      color: overLimit ? ErpColors.danger : primary,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _dueDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                    );
                    if (picked != null) setState(() => _dueDate = picked);
                  },
                  icon: const Icon(Icons.event_outlined, size: 17),
                  label: Text(
                    '${strings.t('Due Date', 'تاريخ الاستحقاق')}: ${_dueDate.year}-${_dueDate.month.toString().padLeft(2, '0')}-${_dueDate.day.toString().padLeft(2, '0')}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _creditNotesCtrl,
            decoration: InputDecoration(
              labelText: strings.t('Notes (Optional)', 'ملاحظات (اختياري)'),
              prefixIcon: const Icon(Icons.notes_outlined),
            ),
          ),
        ],
      ],
    );
  }

  Widget _kvRow(String label, String value, {bool highlight = false, Color? color}) {
    final style = (highlight ? ErpTypography.body(context) : ErpTypography.caption(context))
        .copyWith(
      fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
      color: color,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = ErpColors.primaryOf(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.14) : ErpColors.surface(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? primary : ErpColors.border(context),
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: selected ? primary : ErpColors.textMuted(context)),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ErpTypography.caption(context).copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
