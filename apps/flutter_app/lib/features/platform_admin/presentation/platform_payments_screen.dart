import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformPaymentsScreen extends ConsumerStatefulWidget {
  const PlatformPaymentsScreen({super.key});

  @override
  ConsumerState<PlatformPaymentsScreen> createState() =>
      _PlatformPaymentsScreenState();
}

class _PlatformPaymentsScreenState
    extends ConsumerState<PlatformPaymentsScreen> {
  String _method = 'ALL';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data =
          await callSaasAdmin(ref, 'list_payments') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _items = (data['items'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = extractSaasError(e);
      });
    }
  }

  Future<void> _recordPaymentDialog(ErpStrings strings) async {
    try {
      final custData = await callSaasAdmin(ref, 'list_customers')
          as Map<String, dynamic>;
      final customers = (custData['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      if (!mounted || customers.isEmpty) return;

      String tenantId = customers.first['id'].toString();
      String method = 'CASH';
      final amountCtrl = TextEditingController();
      final refCtrl = TextEditingController();
      final notesCtrl = TextEditingController();
      final idempotencyKey = const Uuid().v4();
      bool submitting = false;

      final ok = await showErpDialog<bool>(
        context: context,
        title: strings.t('Record SaaS Payment', 'تسجيل دفعة اشتراك'),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: tenantId,
                decoration:
                    InputDecoration(labelText: strings.t('Customer', 'العميل')),
                items: [
                  for (final c in customers)
                    DropdownMenuItem(
                      value: c['id'].toString(),
                      child: Text(
                        '${c['store_name'] ?? '—'} (${c['owner_email'] ?? ''})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setModalState(() => tenantId = v);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ErpTextField(
                      label: strings.t('Amount *', 'المبلغ *'),
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: method,
                      decoration: InputDecoration(
                          labelText: strings.t('Method', 'طريقة الدفع')),
                      items: [
                        DropdownMenuItem(
                            value: 'CASH',
                            child: Text(strings.t('Cash', 'نقدي'))),
                        DropdownMenuItem(
                            value: 'BANK_TRANSFER',
                            child:
                                Text(strings.t('Bank Transfer', 'تحويل بنكي'))),
                        DropdownMenuItem(
                            value: 'CARD',
                            child: Text(strings.t('Card', 'بطاقة'))),
                        DropdownMenuItem(
                            value: 'WALLET',
                            child:
                                Text(strings.t('Wallet', 'محفظة إلكترونية'))),
                        DropdownMenuItem(
                            value: 'OTHER',
                            child: Text(strings.t('Other', 'أخرى'))),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => method = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ErpTextField(
                  label: strings.t('Reference Number', 'رقم المرجع / الإيصال'),
                  controller: refCtrl),
              const SizedBox(height: 10),
              ErpTextField(
                  label: strings.t('Notes', 'ملاحظات'), controller: notesCtrl),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ErpButton(
                    label: strings.t('Cancel', 'إلغاء'),
                    variant: ErpButtonVariant.ghost,
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                  const SizedBox(width: 8),
                  ErpButton(
                    label: strings.t('Record Payment', 'حفظ الدفعة'),
                    isLoading: submitting,
                    onPressed: () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                      if (amt <= 0) return;
                      setModalState(() => submitting = true);
                      try {
                        await callSaasAdmin(ref, 'record_payment', {
                          'tenantId': tenantId,
                          'amount': amt,
                          'paymentMethod': method,
                          if (refCtrl.text.trim().isNotEmpty)
                            'referenceNo': refCtrl.text.trim(),
                          if (notesCtrl.text.trim().isNotEmpty)
                            'notes': notesCtrl.text.trim(),
                          'idempotencyKey': idempotencyKey,
                        });
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setModalState(() => submitting = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(extractSaasError(e))),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      if (ok == true) {
        ref.invalidate(platformDashboardProvider);
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(extractSaasError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final filtered = _method == 'ALL'
        ? _items
        : _items.where((e) => e['payment_method'] == _method).toList();
    final totalAmount = filtered.fold<double>(
      0,
      (sum, item) => sum + (double.tryParse('${item['amount'] ?? 0}') ?? 0),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('SaaS Payments Ledger', 'سجل مدفوعات الاشتراكات'),
            subtitle:
                '${strings.t('Total Collected', 'إجمالي المحصل')}: ${fmtMoney(totalAmount)}',
            actions: [
              ErpButton(
                label: strings.t('Record Payment', 'تسجيل دفعة'),
                icon: Icons.add_rounded,
                onPressed: () => _recordPaymentDialog(strings),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in [
                'ALL',
                'CASH',
                'BANK_TRANSFER',
                'CARD',
                'WALLET',
                'OTHER',
              ])
                ChoiceChip(
                  label: Text(m),
                  selected: _method == m,
                  onSelected: (_) => setState(() => _method = m),
                ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          if (_loading)
            const Center(
                child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator()))
          else if (_error != null)
            ErpErrorState(
                title: strings.t('Error', 'خطأ'),
                message: _error!,
                onRetry: _load)
          else if (filtered.isEmpty)
            ErpEmptyState(
                icon: Icons.payments_outlined,
                title: strings.t(
                    'No payments recorded', 'لا توجد مدفوعات مسجلة'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: filtered,
                columns: [
                  ErpColumn(
                    label: strings.t('Date', 'التاريخ'),
                    cellBuilder: (r) => Text(fmtDateTime(r['paid_at'])),
                  ),
                  ErpColumn(
                    label: strings.t('Customer', 'العميل'),
                    cellBuilder: (r) => Text(
                        (r['saas_tenants']?['store_name'] ?? '—').toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Method', 'الطريقة'),
                    cellBuilder: (r) => ErpBadge(
                        label: (r['payment_method'] ?? 'CASH').toString(),
                        tone: ErpBadgeTone.info),
                  ),
                  ErpColumn(
                    label: strings.t('Amount', 'المبلغ'),
                    cellBuilder: (r) => Text(fmtMoney(r['amount'])),
                  ),
                  ErpColumn(
                    label: strings.t('Reference', 'المرجع'),
                    cellBuilder: (r) =>
                        Text((r['reference_no'] ?? '—').toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Notes', 'ملاحظات'),
                    cellBuilder: (r) => Text((r['notes'] ?? '—').toString()),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
