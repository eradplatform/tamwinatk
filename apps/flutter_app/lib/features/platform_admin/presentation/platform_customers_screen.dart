import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformCustomersScreen extends ConsumerStatefulWidget {
  const PlatformCustomersScreen({super.key});

  @override
  ConsumerState<PlatformCustomersScreen> createState() => _PlatformCustomersScreenState();
}

class _PlatformCustomersScreenState extends ConsumerState<PlatformCustomersScreen> {
  String _status = 'ALL';
  String _search = '';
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
      final data = await callSaasAdmin(ref, 'list_customers', {'status': _status}) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _items = (data['items'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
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

  Future<void> _generateCode(Map<String, dynamic> t, ErpStrings strings) async {
    final res = await callSaasAdmin(ref, 'generate_activation_code', {'tenantId': t['id']}) as Map<String, dynamic>;
    final code = res['activationCode']?.toString();
    if (code != null && mounted) {
      await showErpDialog<void>(
        context: context,
        title: strings.t('New Activation Code', 'رمز تفعيل جديد'),
        subtitle: (t['store_name'] ?? '').toString(),
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectableText(code, style: ErpTypography.h1(ctx), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            ErpButton(
              label: strings.t('Copy Code', 'نسخ الرمز'),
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
  }

  Future<void> _toggleStatus(Map<String, dynamic> t) async {
    final isSuspended = t['approval_status'] == 'SUSPENDED';
    await callSaasAdmin(ref, 'update_customer_status', {
      'tenantId': t['id'],
      'status': isSuspended ? 'APPROVED' : 'SUSPENDED',
    });
    ref.invalidate(platformDashboardProvider);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final filtered = _items.where((c) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return (c['store_name'] ?? '').toString().toLowerCase().contains(q) ||
          (c['owner_email'] ?? '').toString().toLowerCase().contains(q) ||
          (c['id'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('SaaS Customers', 'عملاء المنصة (المتاجر)'),
            subtitle: strings.t('Registered stores, devices, subscriptions, and activation codes', 'المتاجر المعتمدة، الأجهزة، الاشتراكات، وأكواد التفعيل'),
            actions: [
              ErpButton(label: strings.t('Refresh', 'تحديث'), icon: Icons.refresh_rounded, variant: ErpButtonVariant.secondary, onPressed: _load),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (code, label) in [
                ('ALL', strings.t('All', 'الكل')),
                ('APPROVED', strings.t('Approved', 'نشط')),
                ('SUSPENDED', strings.t('Suspended', 'موقوف')),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _status == code,
                  onSelected: (_) {
                    setState(() => _status = code);
                    _load();
                  },
                ),
              SizedBox(
                width: 260,
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: strings.t('Search store, email, or Tenant ID...', 'بحث بالمتجر أو البريد أو المعرف...'),
                    suffixIcon: VoiceMicButton(onTextRecognized: (v) => setState(() => _search = v.trim())),
                  ),
                  onChanged: (v) => setState(() => _search = v.trim()),
                ),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_error != null)
            ErpErrorState(title: strings.t('Error', 'خطأ'), message: _error!, onRetry: _load)
          else if (filtered.isEmpty)
            ErpEmptyState(icon: Icons.storefront_outlined, title: strings.t('No customers found', 'لا يوجد عملاء'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: filtered,
                columns: [
                  ErpColumn(label: strings.t('Store', 'المتجر'), cellBuilder: (r) => Text('${r['store_name']} (${r['owner_email']})')),
                  ErpColumn(
                    label: strings.t('Plan', 'الباقة'),
                    cellBuilder: (r) {
                      final subs = (r['saas_subscriptions'] as List<dynamic>? ?? []);
                      final s = subs.isNotEmpty ? subs.first as Map<String, dynamic> : null;
                      return Text((s?['saas_plans']?['name_ar'] ?? s?['saas_plans']?['name'] ?? '—').toString());
                    },
                  ),
                  ErpColumn(
                    label: strings.t('Devices', 'الأجهزة'),
                    cellBuilder: (r) => Text('${(r['saas_devices'] as List<dynamic>? ?? []).length}'),
                  ),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (r) {
                      final s = (r['approval_status'] ?? 'APPROVED').toString();
                      return ErpBadge(label: s, tone: s == 'APPROVED' ? ErpBadgeTone.success : ErpBadgeTone.danger);
                    },
                  ),
                  ErpColumn(
                    label: strings.t('Actions', 'إجراءات'),
                    cellBuilder: (r) {
                      final isSuspended = r['approval_status'] == 'SUSPENDED';
                      return Wrap(
                        spacing: 6,
                        children: [
                          ErpButton(label: strings.t('New Code', 'رمز تفعيل'), variant: ErpButtonVariant.secondary, onPressed: () => _generateCode(r, strings)),
                          ErpButton(
                            label: isSuspended ? strings.t('Activate', 'تفعيل') : strings.t('Suspend', 'إيقاف'),
                            variant: isSuspended ? ErpButtonVariant.secondary : ErpButtonVariant.danger,
                            onPressed: () => _toggleStatus(r),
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
