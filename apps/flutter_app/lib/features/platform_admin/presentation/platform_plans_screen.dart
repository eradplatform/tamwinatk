import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformPlansScreen extends ConsumerWidget {
  const PlatformPlansScreen({super.key});

  Future<void> _openPlanDialog(
    BuildContext context,
    WidgetRef ref,
    ErpStrings strings, {
    Map<String, dynamic>? existing,
  }) async {
    final codeCtrl = TextEditingController(text: existing?['code']?.toString() ?? '');
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final nameArCtrl = TextEditingController(text: existing?['name_ar']?.toString() ?? '');
    final monthlyCtrl = TextEditingController(text: existing?['monthly_price']?.toString() ?? '0');
    final annualCtrl = TextEditingController(text: existing?['annual_price']?.toString() ?? '0');
    final devicesCtrl = TextEditingController(text: existing?['device_limit']?.toString() ?? '2');
    final usersCtrl = TextEditingController(text: existing?['max_users']?.toString() ?? '5');
    final productsCtrl = TextEditingController(text: existing?['max_products']?.toString() ?? '2000');
    final branchesCtrl = TextEditingController(text: existing?['max_branches']?.toString() ?? '1');
    bool isActive = existing?['is_active'] != false;

    final saved = await showErpDialog<bool>(
      context: context,
      title: existing == null ? strings.t('Create Plan', 'إنشاء باقة جديدة') : strings.t('Edit Plan', 'تعديل الباقة'),
      maxWidth: 580,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: ErpTextField(label: strings.t('Code *', 'الكود *'), controller: codeCtrl, enabled: existing == null)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Name (EN) *', 'الاسم (EN) *'), controller: nameCtrl)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Name (AR)', 'الاسم (عربي)'), controller: nameArCtrl)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: ErpTextField(label: strings.t('Monthly Price', 'السعر الشهري'), controller: monthlyCtrl, keyboardType: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Annual Price', 'السعر السنوي'), controller: annualCtrl, keyboardType: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Device Limit', 'حد الأجهزة'), controller: devicesCtrl, keyboardType: TextInputType.number)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: ErpTextField(label: strings.t('Max Users', 'أقصى مستخدمين'), controller: usersCtrl, keyboardType: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Max Products', 'أقصى منتجات'), controller: productsCtrl, keyboardType: TextInputType.number)),
                  const SizedBox(width: 8),
                  Expanded(child: ErpTextField(label: strings.t('Max Branches', 'أقصى فروع'), controller: branchesCtrl, keyboardType: TextInputType.number)),
                ],
              ),
              SwitchListTile(
                title: Text(strings.t('Active Plan', 'باقة نشطة')),
                value: isActive,
                onChanged: (v) => setModalState(() => isActive = v),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ErpButton(label: strings.t('Cancel', 'إلغاء'), variant: ErpButtonVariant.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
                  const SizedBox(width: 8),
                  ErpButton(
                    label: strings.t('Save', 'حفظ'),
                    onPressed: () async {
                      final body = {
                        if (existing == null) 'code': codeCtrl.text.trim(),
                        if (existing != null) 'id': existing['id'],
                        'name': nameCtrl.text.trim(),
                        'nameAr': nameArCtrl.text.trim(),
                        'monthlyPrice': double.tryParse(monthlyCtrl.text.trim()) ?? 0,
                        'annualPrice': double.tryParse(annualCtrl.text.trim()) ?? 0,
                        'deviceLimit': int.tryParse(devicesCtrl.text.trim()) ?? 2,
                        'maxUsers': int.tryParse(usersCtrl.text.trim()) ?? 5,
                        'maxProducts': int.tryParse(productsCtrl.text.trim()) ?? 2000,
                        'maxBranches': int.tryParse(branchesCtrl.text.trim()) ?? 1,
                        'isActive': isActive,
                      };
                      await callSaasAdmin(ref, existing == null ? 'create_plan' : 'update_plan', body);
                      if (ctx.mounted) Navigator.of(ctx).pop(true);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) ref.invalidate(platformPlansProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final asyncPlans = ref.watch(platformPlansProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Plans & Pricing', 'إدارة الباقات والأسعار'),
            subtitle: strings.t('Manage Supabase SaaS plans, limits, and device quotas', 'إدارة باقات المنصة وحدود الأجهزة والمستخدمين'),
            actions: [
              ErpButton(
                label: strings.t('New Plan', 'إضافة باقة'),
                icon: Icons.add_rounded,
                onPressed: () => _openPlanDialog(context, ref, strings),
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          asyncPlans.when(
            loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
            error: (e, _) => ErpErrorState(title: strings.t('Error', 'خطأ'), message: extractSaasError(e), onRetry: () => ref.invalidate(platformPlansProvider)),
            data: (plans) => ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: plans,
                columns: [
                  ErpColumn(label: strings.t('Code', 'الكود'), cellBuilder: (p) => Text((p['code'] ?? '').toString())),
                  ErpColumn(label: strings.t('Name', 'الاسم'), cellBuilder: (p) => Text((p['name_ar'] ?? p['name'] ?? '').toString())),
                  ErpColumn(label: strings.t('Monthly', 'الشهري'), cellBuilder: (p) => Text(fmtMoney(p['monthly_price']))),
                  ErpColumn(label: strings.t('Annual', 'السنوي'), cellBuilder: (p) => Text(fmtMoney(p['annual_price']))),
                  ErpColumn(label: strings.t('Limits', 'الحدود'), cellBuilder: (p) => Text('${p['device_limit']}D • ${p['max_users']}U • ${p['max_products']}P')),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (p) => ErpBadge(
                      label: p['is_active'] == true ? strings.t('Active', 'نشط') : strings.t('Inactive', 'معطل'),
                      tone: p['is_active'] == true ? ErpBadgeTone.success : ErpBadgeTone.neutral,
                    ),
                  ),
                  ErpColumn(
                    label: strings.t('Edit', 'تعديل'),
                    cellBuilder: (p) => ErpButton(
                      label: strings.t('Edit', 'تعديل'),
                      variant: ErpButtonVariant.secondary,
                      onPressed: () => _openPlanDialog(context, ref, strings, existing: p),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
