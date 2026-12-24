import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformSubscriptionsScreen extends ConsumerStatefulWidget {
  const PlatformSubscriptionsScreen({super.key});

  @override
  ConsumerState<PlatformSubscriptionsScreen> createState() =>
      _PlatformSubscriptionsScreenState();
}

class _PlatformSubscriptionsScreenState
    extends ConsumerState<PlatformSubscriptionsScreen> {
  String _status = 'ALL';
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
      final data = await callSaasAdmin(ref, 'list_subscriptions', {
        'status': _status,
      }) as Map<String, dynamic>;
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

  Future<void> _assignDialog(ErpStrings strings) async {
    try {
      final custData = await callSaasAdmin(ref, 'list_customers')
          as Map<String, dynamic>;
      final plansData = await callSaasAdmin(ref, 'list_plans')
          as Map<String, dynamic>;
      final customers = (custData['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final plans = (plansData['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      if (!mounted) return;
      if (customers.isEmpty || plans.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.t(
              'Customers and plans must exist before assigning',
              'يجب وجود عملاء وباقات قبل التعيين',
            )),
          ),
        );
        return;
      }

      String tenantId = customers.first['id'].toString();
      String planId = plans.first['id'].toString();
      String cycle = 'MONTHLY';
      final priceCtrl = TextEditingController(
        text: (plans.first['monthly_price'] ?? 0).toString(),
      );
      final discountCtrl = TextEditingController(text: '0');
      bool submitting = false;

      final ok = await showErpDialog<bool>(
        context: context,
        title: strings.t('Assign Subscription Plan', 'تعيين باقة اشتراك'),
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
              DropdownButtonFormField<String>(
                initialValue: planId,
                decoration:
                    InputDecoration(labelText: strings.t('Plan', 'الباقة')),
                items: [
                  for (final p in plans)
                    DropdownMenuItem(
                      value: p['id'].toString(),
                      child: Text(
                        '${p['name_ar'] ?? p['name']} (${p['monthly_price']})',
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    final p = plans.firstWhere((e) => e['id'] == v);
                    setModalState(() {
                      planId = v;
                      priceCtrl.text = (cycle == 'ANNUAL'
                              ? p['annual_price']
                              : p['monthly_price'])
                          .toString();
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: cycle,
                decoration: InputDecoration(
                    labelText: strings.t('Billing Cycle', 'دورة الفوترة')),
                items: [
                  DropdownMenuItem(
                      value: 'WEEKLY',
                      child: Text(strings.t('Weekly (7 days)', 'أسبوعي (7 أيام)'))),
                  DropdownMenuItem(
                      value: 'MONTHLY',
                      child: Text(strings.t('Monthly (30 days)', 'شهري (30 يوم)'))),
                  DropdownMenuItem(
                      value: 'ANNUAL',
                      child: Text(strings.t('Yearly (365 days)', 'سنوي (365 يوم)'))),
                ],
                onChanged: (v) {
                  if (v != null) {
                    final p = plans.firstWhere((e) => e['id'] == planId);
                    setModalState(() {
                      cycle = v;
                      priceCtrl.text = (v == 'ANNUAL'
                              ? p['annual_price']
                              : p['monthly_price'])
                          .toString();
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ErpTextField(
                      label: strings.t('Agreed Price', 'السعر المتفق عليه'),
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ErpTextField(
                      label: strings.t('Discount', 'الخصم'),
                      controller: discountCtrl,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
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
                    label: strings.t('Assign', 'تعيين'),
                    isLoading: submitting,
                    onPressed: () async {
                      setModalState(() => submitting = true);
                      try {
                        await callSaasAdmin(ref, 'assign_subscription', {
                          'tenantId': tenantId,
                          'planId': planId,
                          'agreedPrice':
                              double.tryParse(priceCtrl.text.trim()) ?? 0,
                          'discountAmount':
                              double.tryParse(discountCtrl.text.trim()) ?? 0,
                          'durationDays': cycle == 'WEEKLY'
                              ? 7
                              : (cycle == 'ANNUAL' ? 365 : 30),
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

  Future<void> _showTokenDialog(String code, String? expiresAt, ErpStrings strings) async {
    if (!mounted) return;
    await showErpDialog<void>(
      context: context,
      title: strings.t('New Activation Token', 'رمز التفعيل الجديد'),
      subtitle: strings.t(
        'Send this token to the customer. Offline access will remain active until ${fmtDate(expiresAt)}.',
        'أرسل هذا الرمز للعميل. سيعمل التطبيق دون إنترنت حتى تاريخ ${fmtDate(expiresAt)}.',
      ),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(code, style: ErpTypography.h1(ctx), textAlign: TextAlign.center),
          const SizedBox(height: 14),
          ErpButton(
            label: strings.t('Copy Token', 'نسخ الرمز'),
            icon: Icons.copy_rounded,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _renewDialog(Map<String, dynamic> sub, ErpStrings strings) async {
    String period = 'MONTHLY';
    final daysCtrl = TextEditingController(text: '30');
    bool submitting = false;
    Map<String, dynamic>? result;
    final ok = await showErpDialog<bool>(
      context: context,
      title: strings.t('Renew & Issue New Token', 'تجديد الاشتراك وإصدار رمز جديد'),
      subtitle: strings.t(
        'Extends subscription duration and generates a new activation token',
        'يمدد مدة الاشتراك ويولّد رمز تفعيل جديد للعميل',
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: period,
              decoration: InputDecoration(
                  labelText: strings.t('Renewal Period', 'فترة التجديد')),
              items: [
                DropdownMenuItem(
                    value: 'WEEKLY',
                    child: Text(strings.t('Weekly (7 days)', 'أسبوعي (7 أيام)'))),
                DropdownMenuItem(
                    value: 'MONTHLY',
                    child: Text(strings.t('Monthly (30 days)', 'شهري (30 يوم)'))),
                DropdownMenuItem(
                    value: 'YEARLY',
                    child: Text(strings.t('Yearly (365 days)', 'سنوي (365 يوم)'))),
                DropdownMenuItem(
                    value: 'CUSTOM',
                    child: Text(strings.t('Custom Days', 'أيام مخصصة'))),
              ],
              onChanged: (v) {
                if (v != null) {
                  setModalState(() {
                    period = v;
                    if (v == 'WEEKLY') daysCtrl.text = '7';
                    if (v == 'MONTHLY') daysCtrl.text = '30';
                    if (v == 'YEARLY') daysCtrl.text = '365';
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            ErpTextField(
              label: strings.t('Duration (Days)', 'المدة (بالأيام)'),
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setModalState(() => period = 'CUSTOM'),
            ),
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
                  label: strings.t('Renew & Issue Token', 'تجديد وإصدار الرمز'),
                  isLoading: submitting,
                  onPressed: () async {
                    setModalState(() => submitting = true);
                    try {
                      result = await callSaasAdmin(ref, 'renew_subscription', {
                        'subscriptionId': sub['id'],
                        'durationDays': int.tryParse(daysCtrl.text.trim()) ?? 30,
                        'generateCode': true,
                      }) as Map<String, dynamic>;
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
      final code = result?['activationCode']?.toString();
      final exp = result?['subscription']?['expires_at']?.toString();
      if (code != null) {
        await _showTokenDialog(code, exp, strings);
      }
    }
  }

  Future<void> _setStatus(String subscriptionId, String status) async {
    try {
      await callSaasAdmin(ref, 'set_subscription_status', {
        'subscriptionId': subscriptionId,
        'status': status,
      });
      ref.invalidate(platformDashboardProvider);
      await _load();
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Subscriptions Management', 'إدارة الاشتراكات'),
            subtitle: strings.t(
              'Manual renewals, expirations, and plan assignments',
              'التجديد اليدوي، تواريخ الانتهاء، وتعيين الباقات',
            ),
            actions: [
              ErpButton(
                label: strings.t('Assign Plan', 'تعيين باقة'),
                icon: Icons.add_card_rounded,
                onPressed: () => _assignDialog(strings),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in ['ALL', 'ACTIVE', 'EXPIRED', 'SUSPENDED', 'CANCELLED'])
                ChoiceChip(
                  label: Text(s),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() => _status = s);
                    _load();
                  },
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
          else if (_items.isEmpty)
            ErpEmptyState(
                icon: Icons.card_membership_outlined,
                title: strings.t('No subscriptions found', 'لا توجد اشتراكات'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: _items,
                columns: [
                  ErpColumn(
                    label: strings.t('Customer', 'العميل'),
                    cellBuilder: (r) => Text(
                        (r['saas_tenants']?['store_name'] ?? '—').toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Plan', 'الباقة'),
                    cellBuilder: (r) => Text((r['saas_plans']?['name_ar'] ??
                            r['saas_plans']?['name'] ??
                            '—')
                        .toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Agreed Price', 'السعر'),
                    cellBuilder: (r) => Text(fmtMoney(r['agreed_price'])),
                  ),
                  ErpColumn(
                    label: strings.t('Discount', 'الخصم'),
                    cellBuilder: (r) => Text(fmtMoney(r['discount_amount'])),
                  ),
                  ErpColumn(
                    label: strings.t('Expires', 'الانتهاء'),
                    cellBuilder: (r) => Text(fmtDate(r['expires_at'])),
                  ),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (r) {
                      final s = (r['status'] ?? 'ACTIVE').toString();
                      return ErpBadge(
                        label: '$s • ${r['payment_status'] ?? 'UNPAID'}',
                        tone: s == 'ACTIVE'
                            ? ErpBadgeTone.success
                            : (s == 'EXPIRED' || s == 'SUSPENDED'
                                ? ErpBadgeTone.danger
                                : ErpBadgeTone.warning),
                      );
                    },
                  ),
                  ErpColumn(
                    label: strings.t('Actions', 'إجراءات'),
                    cellBuilder: (r) {
                      final s = (r['status'] ?? 'ACTIVE').toString();
                      return Wrap(
                        spacing: 6,
                        children: [
                          ErpButton(
                            label: strings.t('Renew', 'تجديد'),
                            variant: ErpButtonVariant.secondary,
                            onPressed: () => _renewDialog(r, strings),
                          ),
                          ErpButton(
                            label: s == 'SUSPENDED'
                                ? strings.t('Reactivate', 'إعادة تفعيل')
                                : strings.t('Suspend', 'إيقاف'),
                            variant: s == 'SUSPENDED'
                                ? ErpButtonVariant.secondary
                                : ErpButtonVariant.danger,
                            onPressed: () => _setStatus(
                              r['id'].toString(),
                              s == 'SUSPENDED' ? 'ACTIVE' : 'SUSPENDED',
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
