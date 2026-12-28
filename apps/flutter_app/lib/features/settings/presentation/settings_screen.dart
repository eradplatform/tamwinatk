import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/customize_panel.dart';

/// Fetches company key/value settings from GET /settings.
final systemSettingsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/settings');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches database backup snapshots from GET /backups.
final backupsListProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/backups');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// 3-tab System Settings, Store Configuration, Condition Alerts & Database Backups Screen.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _scanningAlerts = false;
  bool _creatingBackup = false;
  bool _savingStoreProfile = false;
  bool _storeProfileHydrated = false;
  final _storeNameCtrl = TextEditingController();
  final _storePhoneCtrl = TextEditingController();
  final _storeAddressCtrl = TextEditingController();
  final _taxNumberCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController(text: 'YER');
  final _receiptFooterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _storeNameCtrl.dispose();
    _storePhoneCtrl.dispose();
    _storeAddressCtrl.dispose();
    _taxNumberCtrl.dispose();
    _currencyCtrl.dispose();
    _receiptFooterCtrl.dispose();
    super.dispose();
  }

  void _hydrateStoreProfile(List<Map<String, dynamic>> rows) {
    if (_storeProfileHydrated) return;
    final map = <String, String>{};
    for (final r in rows) {
      final k = (r['key'] ?? '').toString().trim();
      final v = (r['value'] ?? '').toString().trim();
      if (k.isNotEmpty) map[k] = v;
    }
    _storeNameCtrl.text =
        map['store_name'] ?? map['businessName'] ?? map['company_name'] ?? '';
    _storePhoneCtrl.text = map['store_phone'] ?? map['phone'] ?? '';
    _storeAddressCtrl.text = map['store_address'] ?? map['address'] ?? '';
    _taxNumberCtrl.text = map['tax_number'] ?? map['vat_number'] ?? '';
    _currencyCtrl.text = map['currency'] ?? map['default_currency'] ?? 'YER';
    _receiptFooterCtrl.text = map['receipt_footer'] ?? '';
    _storeProfileHydrated = true;
  }

  Future<void> _saveStoreProfile() async {
    final strings = ErpStrings.of(context);
    final name = _storeNameCtrl.text.trim();
    if (name.isEmpty) {
      ErpToast.show(
        context,
        strings.t('Please enter the store / business name', 'يرجى إدخال اسم المتجر / المنشأة'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }
    setState(() => _savingStoreProfile = true);
    try {
      await ref.read(dioProvider).patch('/settings', data: {
        'store_name': name,
        'businessName': name,
        'store_phone': _storePhoneCtrl.text.trim(),
        'store_address': _storeAddressCtrl.text.trim(),
        'tax_number': _taxNumberCtrl.text.trim(),
        'currency': _currencyCtrl.text.trim().isEmpty ? 'YER' : _currencyCtrl.text.trim(),
        'receipt_footer': _receiptFooterCtrl.text.trim(),
      });
      _storeProfileHydrated = false;
      ref.invalidate(systemSettingsProvider);
      ref.invalidate(workspaceInfoProvider);
      ref.invalidate(tenantInfoProvider);
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Store info saved — will appear in reports & statements',
            'تم حفظ معلومات المنشأة — ستظهر في التقارير وكشف الحساب',
          ),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _savingStoreProfile = false);
    }
  }

  String _errMsg(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final m = data['message'];
        return m is List ? m.join(', ') : m.toString();
      }
      return error.message ?? error.toString();
    }
    return error.toString();
  }

  Future<void> _scanConditionAlerts() async {
    setState(() => _scanningAlerts = true);
    try {
      final strings = ErpStrings.of(context);
      final res = await ref.read(dioProvider).post('/notifications/scan');
      ref.invalidate(notificationsProvider);
      final data = res.data as Map<String, dynamic>? ?? {};
      final created = data['createdCount'] ?? 0;
      final skipped = data['skippedDuplicates'] ?? 0;
      if (mounted) {
        ErpToast.show(
          context,
          strings.t(
            'Scan complete: $created new alert(s), $skipped already active',
            'اكتمل الفحص: $created تنبيه جديد، $skipped نشط مسبقاً',
          ),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _scanningAlerts = false);
    }
  }

  Future<void> _openUpsertSettingDialog({String? initialKey, String? initialValue}) async {
    final strings = ErpStrings.of(context);
    final keyCtrl = TextEditingController(text: initialKey ?? 'store_name');
    final valueCtrl = TextEditingController(text: initialValue ?? '');
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Upsert Store Setting', 'إضافة / تعديل إعداد المتجر'),
      subtitle: strings.t(
        'Stores company-level configuration parameters in database',
        'حفظ إعدادات المتجر في قاعدة البيانات',
      ),
      maxWidth: 440,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(
              label: strings.t('Setting Key *', 'مفتاح الإعداد *'),
              controller: keyCtrl,
              hintText: 'store_name / currency / receipt_footer',
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Setting Value *', 'قيمة الإعداد *'),
              controller: valueCtrl,
              hintText: strings.t('Value', 'القيمة'),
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
                  label: strings.t('Save Setting', 'حفظ الإعداد'),
                  isLoading: saving,
                  onPressed: saving
                      ? null
                      : () async {
                          if (keyCtrl.text.trim().isEmpty) return;
                          setModalState(() => saving = true);
                          try {
                            await ref.read(dioProvider).patch('/settings', data: {
                              'key': keyCtrl.text.trim(),
                              'value': valueCtrl.text.trim(),
                            });
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            _storeProfileHydrated = false;
                            ref.invalidate(systemSettingsProvider);
                            ref.invalidate(workspaceInfoProvider);
                            ref.invalidate(tenantInfoProvider);
                            if (mounted) {
                              ErpToast.show(
                                context,
                                strings.t('Setting saved', 'تم حفظ الإعداد'),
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

  Future<void> _createBackup() async {
    final strings = ErpStrings.of(context);
    setState(() => _creatingBackup = true);
    try {
      final res = await ref.read(dioProvider).post('/backups/create');
      ref.invalidate(backupsListProvider);
      final name = (res.data as Map?)?['fileName'] ?? 'snapshot.sql';
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Backup snapshot created: $name', 'تم إنشاء نسخة احتياطية: $name'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    } finally {
      if (mounted) setState(() => _creatingBackup = false);
    }
  }

  Future<void> _verifyRestore(Map<String, dynamic> backup) async {
    final strings = ErpStrings.of(context);
    final id = backup['id']?.toString() ?? '';
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Verify & Queue Restore', 'التحقق وجدولة الاستعادة'),
      message: strings.t(
        'Verify backup integrity and queue restoration check for "$id"?',
        'التحقق من سلامة النسخة الاحتياطية وجدولة الاستعادة للملف "$id"؟',
      ),
      confirmLabel: strings.t('Verify & Queue', 'تحقق وجدولة'),
    );
    if (!confirmed || !mounted) return;

    try {
      final res = await ref.read(dioProvider).post('/backups/$id/restore');
      final status = (res.data as Map?)?['status'] ?? 'RESTORE_QUEUED';
      if (mounted) {
        ErpToast.show(context, '$id: $status', tone: ErpBadgeTone.success);
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);
    final settingsAsync = ref.watch(systemSettingsProvider);
    final backupsAsync = ref.watch(backupsListProvider);

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          ErpSectionHeader(
            title: strings.t('System Settings & Administration', 'إعدادات وإدارة النظام'),
            subtitle: strings.t(
              'Localization, appearance, condition alert engine, store configuration & backups',
              'اللغة والمظهر ومحرك التنبيهات وإعدادات المتجر والنسخ الاحتياطي',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              runSpacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Scan Condition Alerts', 'فحص التنبيهات'),
                  icon: Icons.radar_outlined,
                  variant: ErpButtonVariant.secondary,
                  isLoading: _scanningAlerts,
                  onPressed: _scanningAlerts ? null : _scanConditionAlerts,
                ),
                ErpButton(
                  label: strings.t('Create Backup', 'إنشاء نسخة احتياطية'),
                  icon: Icons.backup_outlined,
                  isLoading: _creatingBackup,
                  onPressed: _creatingBackup ? null : _createBackup,
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          Container(
            decoration: BoxDecoration(
              color: ErpColors.surface(context),
              borderRadius: BorderRadius.circular(ErpRadius.md),
              border: Border.all(color: ErpColors.border(context)),
            ),
            child: TabBar(
              controller: _tabController,
              tabs: [
                Tab(text: strings.t('Appearance & Alerts', 'المظهر والتنبيهات')),
                Tab(text: strings.t('Store Configuration', 'إعدادات المتجر')),
                Tab(text: strings.t('Database Backups', 'النسخ الاحتياطي')),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
              ],
            ),
          ),
        ],
        body: TabBarView(
              controller: _tabController,
              children: [
                ListView(
                  children: [
                    ErpCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          SwitchListTile(
                            title: Text(strings.t('Arabic Language (RTL)', 'اللغة العربية (RTL)')),
                            subtitle: Text(
                              strings.t(
                                'Current locale: ${locale.languageCode.toUpperCase()}',
                                'اللغة الحالية: ${locale.languageCode == 'ar' ? 'العربية' : 'الإنجليزية'}',
                              ),
                            ),
                            value: locale.languageCode == 'ar',
                            onChanged: (isArabic) {
                              ref.read(localeProvider.notifier).state =
                                  isArabic ? const Locale('ar') : const Locale('en');
                            },
                          ),
                          const Divider(height: 1),
                          SwitchListTile(
                            title: Text(strings.t('Dark Theme', 'الوضع الليلي')),
                            subtitle: Text(
                              strings.t(
                                'Current mode: ${themeMode.name}',
                                'الوضع الحالي: ${themeMode == ThemeMode.dark ? 'داكن' : (themeMode == ThemeMode.light ? 'فاتح' : 'تلقائي')}',
                              ),
                            ),
                            value: themeMode == ThemeMode.dark,
                            onChanged: (isDark) {
                              ref.read(themeModeProvider.notifier).state =
                                  isDark ? ThemeMode.dark : ThemeMode.light;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ErpSpacing.sm),
                    ErpCard(
                      child: Row(
                        children: [
                          Icon(
                            Icons.palette_outlined,
                            size: 28,
                            color: ErpColors.primaryOf(context),
                          ),
                          const SizedBox(width: ErpSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.t('Theme & UI Customize Studio', 'استوديو تخصيص الواجهة والألوان'),
                                  style: ErpTypography.h3(context),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  strings.t(
                                    'Customize primary accent color, background canvas, sidebar style, font size, corner radius, density, shadows, and animations live.',
                                    'خصص اللون الأساسي والخلفية والقائمة الجانبية وحجم الخط والزوايا والظلال والحركات مباشرة.',
                                  ),
                                  style: ErpTypography.caption(context),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ErpSpacing.md),
                          ErpButton(
                            label: strings.t('Open Customizer', 'فتح التخصيص'),
                            icon: Icons.tune_rounded,
                            onPressed: () => showCustomizePanel(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ErpSpacing.sm),
                    ErpCard(
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active_outlined, size: 28),
                          const SizedBox(width: ErpSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  strings.t('Automated Condition Alert Engine', 'محرك التنبيهات التلقائي'),
                                  style: ErpTypography.h3(context),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  strings.t(
                                    'Scans live Out-of-Stock, Low-Stock, Expired/Expiring batches, Pending POs, and Customer Credit Limits without duplicate spam.',
                                    'يفحص نفاد المخزون وانخفاضه وتواريخ الصلاحية وأوامر الشراء المعلقة وحدود ائتمان العملاء.',
                                  ),
                                  style: ErpTypography.caption(context),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: ErpSpacing.md),
                          ErpButton(
                            label: strings.t('Run Scan', 'تشغيل الفحص'),
                            isLoading: _scanningAlerts,
                            onPressed: _scanningAlerts ? null : _scanConditionAlerts,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                settingsAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Failed to load store settings', 'فشل تحميل إعدادات المتجر'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(systemSettingsProvider),
                  ),
                  data: (rows) {
                    _hydrateStoreProfile(rows);
                    return ListView(
                      children: [
                        ErpCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.storefront_outlined, size: 22),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          strings.t('Store / Business Identity', 'معلومات المتجر / المنشأة'),
                                          style: ErpTypography.h3(context),
                                        ),
                                        Text(
                                          strings.t(
                                            'This name and info appear on all PDF/Excel reports, invoices, and customer statements',
                                            'يظهر هذا الاسم والمعلومات في جميع التقارير والفواتير وكشوف حسابات العملاء',
                                          ),
                                          style: ErpTypography.caption(context),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: ErpSpacing.md),
                              LayoutBuilder(
                                builder: (ctx, box) {
                                  final twoCol = box.maxWidth >= 620;
                                  final fieldW = twoCol
                                      ? (box.maxWidth - ErpSpacing.sm) / 2
                                      : box.maxWidth;
                                  return Wrap(
                                    spacing: ErpSpacing.sm,
                                    runSpacing: ErpSpacing.sm,
                                    children: [
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Store / System Name *', 'اسم المنشأة / البقالة *'),
                                          hintText: strings.t('e.g. Al-Muafa Grocery', 'مثال: بقالة المعافا أو بقالة أيمن'),
                                          controller: _storeNameCtrl,
                                        ),
                                      ),
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Phone Number', 'رقم الهاتف'),
                                          hintText: '77xxxxxxx',
                                          controller: _storePhoneCtrl,
                                        ),
                                      ),
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Address', 'العنوان'),
                                          controller: _storeAddressCtrl,
                                        ),
                                      ),
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Tax / VAT Number', 'الرقم الضريبي'),
                                          controller: _taxNumberCtrl,
                                        ),
                                      ),
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Currency', 'العملة'),
                                          hintText: 'YER',
                                          controller: _currencyCtrl,
                                        ),
                                      ),
                                      SizedBox(
                                        width: fieldW,
                                        child: ErpTextField(
                                          label: strings.t('Receipt Footer', 'تذييل الفاتورة'),
                                          controller: _receiptFooterCtrl,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: ErpSpacing.md),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: ErpButton(
                                  label: strings.t('Save Store Info', 'حفظ معلومات المنشأة'),
                                  icon: Icons.save_outlined,
                                  isLoading: _savingStoreProfile,
                                  onPressed: _savingStoreProfile ? null : _saveStoreProfile,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: ErpSpacing.md),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: ErpButton(
                            label: strings.t('Add / Update Setting', 'إضافة / تحديث إعداد متقدم'),
                            icon: Icons.tune_outlined,
                            variant: ErpButtonVariant.secondary,
                            onPressed: () => _openUpsertSettingDialog(),
                          ),
                        ),
                        const SizedBox(height: ErpSpacing.xs),
                        ErpDataTable<Map<String, dynamic>>(
                          rows: rows,
                          emptyTitle: strings.t('No custom store settings defined yet', 'لا توجد إعدادات متجر مخصصة بعد'),
                          columns: [
                            ErpColumn(
                              label: strings.t('Setting Key', 'المفتاح'),
                              cellBuilder: (r) =>
                                  Text(r['key']?.toString() ?? '', style: ErpTypography.h3(context)),
                            ),
                            ErpColumn(
                              label: strings.t('Value', 'القيمة'),
                              cellBuilder: (r) =>
                                  Text(r['value']?.toString() ?? '', style: ErpTypography.body(context)),
                            ),
                            ErpColumn(
                              label: strings.t('Action', 'إجراء'),
                              cellBuilder: (r) => ErpButton(
                                label: strings.t('Edit', 'تعديل'),
                                variant: ErpButtonVariant.ghost,
                                onPressed: () => _openUpsertSettingDialog(
                                  initialKey: r['key']?.toString(),
                                  initialValue: r['value']?.toString(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                backupsAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Failed to load backups', 'فشل تحميل النسخ الاحتياطية'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(backupsListProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: Column(
                      children: [
                        ErpDataTable<Map<String, dynamic>>(
                          rows: rows,
                          emptyTitle: strings.t('No backup snapshots created yet', 'لا توجد نسخ احتياطية بعد'),
                          columns: [
                            ErpColumn(
                              label: strings.t('Snapshot File', 'ملف النسخة'),
                              cellBuilder: (r) => Text(
                                r['fileName']?.toString() ?? '',
                                style: ErpTypography.h3(context),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('Size', 'الحجم'),
                              cellBuilder: (r) => Text(
                                '${r['sizeBytes'] ?? 0} bytes',
                                style: ErpTypography.body(context),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('Created At', 'تاريخ الإنشاء'),
                              cellBuilder: (r) => Text(
                                r['createdAt']?.toString().replaceFirst('T', ' ').split('.').first ??
                                    '—',
                                style: ErpTypography.caption(context),
                              ),
                            ),
                            ErpColumn(
                              label: strings.t('Action', 'إجراء'),
                              cellBuilder: (r) => ErpButton(
                                label: strings.t('Verify Restore', 'تحقق من الاستعادة'),
                                variant: ErpButtonVariant.secondary,
                                onPressed: () => _verifyRestore(r),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: ErpSpacing.lg),
                        ErpCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.t('About Tamwinatak', 'حول تمويناتك'),
                                style: ErpTypography.h3(context),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                strings.t('Application Identity & Version', 'هوية التطبيق والإصدار'),
                                style: ErpTypography.caption(context),
                              ),
                              const SizedBox(height: ErpSpacing.md),
                              const Row(
                                children: [
                                  TamwinatakBrandMark(
                                    size: 52,
                                    showWordmark: true,
                                    showTagline: true,
                                  ),
                                  Spacer(),
                                  ErpBadge(
                                    label: 'v1.0.0',
                                    tone: ErpBadgeTone.primary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
  }
}
