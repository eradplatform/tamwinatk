import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';

/// Fetches all users in the active tenant from GET /users.
final adminUsersProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/users');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches system and custom RBAC roles from GET /roles.
final adminRolesProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/roles');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches assignable permission catalog from GET /permissions.
final adminPermissionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/permissions');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches immutable tenant audit logs from GET /audit-logs.
final adminAuditLogsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/audit-logs');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// 3-tab Governance & Security Administration Screen:
/// 1. Users (create, suspend/activate, unlock, password reset)
/// 2. Roles & Permissions (inspect matrix, create & delete custom RBAC roles)
/// 3. Immutable Audit Logs (action history, entity type, actor, IP address)
class UsersRolesScreen extends ConsumerStatefulWidget {
  final int initialIndex;

  const UsersRolesScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<UsersRolesScreen> createState() => _UsersRolesScreenState();
}

class _UsersRolesScreenState extends ConsumerState<UsersRolesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 2),
    );
  }

  @override
  void didUpdateWidget(covariant UsersRolesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      final target = widget.initialIndex.clamp(0, 2);
      if (_tabController.index != target) _tabController.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refreshAll() {
    ref.invalidate(adminUsersProvider);
    ref.invalidate(adminRolesProvider);
    ref.invalidate(adminPermissionsProvider);
    ref.invalidate(adminAuditLogsProvider);
  }

  String _localizedModule(String module, ErpStrings strings) {
    if (!strings.isArabic) return module;
    return const <String, String>{
      'system': 'النظام',
      'dashboard': 'لوحة التحكم',
      'pos': 'نقطة البيع',
      'sales': 'المبيعات',
      'cash': 'الصناديق النقدية',
      'products': 'المنتجات',
      'inventory': 'المخزون',
      'purchasing': 'المشتريات',
      'suppliers': 'الموردون',
      'customers': 'العملاء',
      'loyalty': 'الولاء',
      'accounting': 'المحاسبة',
      'reports': 'التقارير',
      'users': 'المستخدمون',
      'roles': 'الأدوار والصلاحيات',
      'organization': 'الفروع والمستودعات',
      'workforce': 'الموظفون والحضور',
      'audit': 'سجل التدقيق',
      'settings': 'الإعدادات',
      'backups': 'النسخ الاحتياطي',
      'sync': 'المزامنة',
    }[module] ?? module;
  }

  String _localizedPermissionDesc(String code, String fallback, ErpStrings strings) {
    if (!strings.isArabic) return fallback;
    return const <String, String>{
      '*': 'صلاحية كاملة على جميع أقسام النظام',
      'dashboard.view': 'عرض لوحة التحكم والإحصائيات',
      'pos.checkout': 'إتمام عمليات البيع في نقطة البيع',
      'pos.sell': 'البيع عبر شاشة نقطة البيع',
      'pos.return': 'إجراء مرتجعات نقطة البيع',
      'sales.view': 'عرض فواتير المبيعات',
      'sales.cancel': 'إلغاء فواتير المبيعات',
      'sales.return': 'معالجة مرتجعات المبيعات',
      'cash.view': 'عرض الصناديق النقدية والورديات',
      'cash.manage': 'إدارة الصناديق وتسوية الورديات',
      'products.read': 'عرض المنتجات',
      'products.write': 'إضافة وتعديل المنتجات',
      'products.view': 'عرض المنتجات والتصنيفات والوحدات',
      'products.manage': 'إدارة المنتجات والتصنيفات والوحدات',
      'products.import': 'استيراد المنتجات بالجملة',
      'products.export': 'تصدير قائمة المنتجات',
      'inventory.read': 'عرض المخزون',
      'inventory.view': 'عرض أرصدة المخزون والدفعات والحركات',
      'inventory.adjust': 'تسوية وتعديل كميات المخزون',
      'inventory.transfer': 'إنشاء واستلام التحويلات المخزنية',
      'inventory.stocktake': 'تنفيذ الجرد الفعلي للمخزون',
      'purchasing.write': 'إنشاء فواتير المشتريات',
      'suppliers.view': 'عرض قائمة الموردين',
      'suppliers.manage': 'إضافة وتعديل بيانات الموردين',
      'purchases.view': 'عرض أوامر وفواتير الشراء',
      'purchases.manage': 'إنشاء واعتماد أوامر الشراء',
      'purchases.receive': 'استلام البضائع إلى المستودع',
      'purchases.pay': 'تسجيل مدفوعات الموردين',
      'purchases.return': 'معالجة مرتجعات المشتريات',
      'customers.view': 'عرض ملفات العملاء وكشوف الحساب',
      'customers.manage': 'إدارة حسابات العملاء وحدود الائتمان',
      'customers.collect': 'تحصيل مدفوعات العملاء',
      'loyalty.manage': 'إدارة برامج الولاء',
      'accounting.read': 'عرض الحسابات',
      'accounting.write': 'ترحيل القيود المحاسبية',
      'accounting.view': 'عرض شجرة الحسابات ودفاتر الأستاذ',
      'accounting.manage': 'إدارة شجرة الحسابات',
      'accounting.journal': 'إنشاء القيود اليومية المزدوجة',
      'accounting.close': 'إقفال الفترات المحاسبية',
      'expenses.manage': 'تسجيل وتصنيف المصروفات',
      'accounting.reports': 'عرض القوائم المالية',
      'reports.view': 'عرض التقارير التشغيلية والتحليلية',
      'reports.export': 'تصدير التقارير (PDF / Excel / CSV)',
      'users.view': 'عرض المستخدمين وسجل الدخول',
      'users.manage': 'إنشاء وإيقاف وفك حظر المستخدمين',
      'roles.view': 'عرض الأدوار والصلاحيات',
      'roles.manage': 'إدارة الأدوار والصلاحيات',
      'org.view': 'عرض الشركة والفروع والمستودعات',
      'org.manage': 'إدارة الفروع والمستودعات',
      'attendance.view': 'عرض سجل حضور الموظفين',
      'attendance.manage': 'تسجيل الحضور والانصراف للموظفين',
      'audit.view': 'عرض سجل التدقيق',
      'settings.manage': 'إدارة إعدادات المتجر والضرائب',
      'backups.manage': 'إنشاء واستعادة النسخ الاحتياطية',
      'sync.access': 'مزامنة البيانات دون اتصال',
      'sync.manage': 'معالجة تعارضات المزامنة وإدارة الأجهزة',
    }[code] ?? fallback;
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

  Future<void> _openCreateUserDialog() async {
    final strings = ErpStrings.of(context);
    final roles = await ref.read(adminRolesProvider.future);
    final workspace = await ref.read(workspaceInfoProvider.future);
    if (!mounted) return;
    if (roles.isEmpty) {
      ErpToast.show(
        context,
        strings.t('Please wait for roles to load or create a role first', 'يرجى الانتظار لتحميل الأدوار أو إنشاء دور أولاً'),
        tone: ErpBadgeTone.warning,
      );
      return;
    }

    final usernameCtrl = TextEditingController();
    final fullNameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: 'Welcome@123');
    String roleId = roles.first['id'].toString();
    String? branchId = workspace.branches.isNotEmpty ? workspace.branches.first.id : null;
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Create User Account', 'إنشاء حساب مستخدم'),
      subtitle: strings.t('Enforces tenant plan user quota & assigns RBAC role', 'يطبق حد المستخدمين في الباقة ويعين دور الصلاحيات'),
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(label: strings.t('Username *', 'اسم المستخدم *'), controller: usernameCtrl, hintText: 'cashier02'),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Full Name *', 'الاسم الكامل *'), controller: fullNameCtrl, hintText: 'Ali Mansour'),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Email', 'البريد الإلكتروني'), controller: emailCtrl, hintText: 'ali@store.com'),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: strings.t('Temporary Password *', 'كلمة المرور المؤقتة *'),
              controller: passwordCtrl,
              obscureText: true,
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('Role', 'الدور'),
              value: roleId,
              items: roles
                  .map((r) => DropdownMenuItem(
                        value: r['id'].toString(),
                        child: Text(r['name']?.toString() ?? ''),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) setModalState(() => roleId = v);
              },
            ),
            if (workspace.branches.isNotEmpty) ...[
              const SizedBox(height: ErpSpacing.sm),
              ErpDropdown<String>(
                label: strings.t('Primary Branch', 'الفرع الرئيسي'),
                value: branchId,
                items: workspace.branches
                    .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                    .toList(),
                onChanged: (v) => setModalState(() => branchId = v),
              ),
            ],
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
                  label: strings.t('Create User', 'إنشاء المستخدم'),
                  isLoading: saving,
                  onPressed: saving
                      ? null
                      : () async {
                          if (usernameCtrl.text.trim().isEmpty ||
                              fullNameCtrl.text.trim().isEmpty ||
                              passwordCtrl.text.length < 8) {
                            ErpToast.show(
                              context,
                              strings.t(
                                'Username, full name, and 8+ char password required',
                                'اسم المستخدم والاسم الكامل وكلمة مرور من ٨ أحرف على الأقل مطلوبة',
                              ),
                              tone: ErpBadgeTone.warning,
                            );
                            return;
                          }
                          setModalState(() => saving = true);
                          try {
                            await ref.read(dioProvider).post('/users', data: {
                              'username': usernameCtrl.text.trim(),
                              'fullName': fullNameCtrl.text.trim(),
                              if (emailCtrl.text.trim().isNotEmpty) 'email': emailCtrl.text.trim(),
                              'password': passwordCtrl.text,
                              'roleId': roleId,
                              if (branchId != null) 'branchId': branchId,
                            });
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            _refreshAll();
                            if (mounted) {
                              ErpToast.show(
                                context,
                                strings.t('User created successfully', 'تم إنشاء المستخدم بنجاح'),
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

  Future<void> _toggleUserStatus(Map<String, dynamic> user) async {
    final strings = ErpStrings.of(context);
    final currentStatus = user['status']?.toString() ?? 'ACTIVE';
    final isSuspended = currentStatus == 'SUSPENDED';
    final nextStatus = isSuspended ? 'ACTIVE' : 'SUSPENDED';
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: isSuspended ? strings.t('Activate User', 'تفعيل المستخدم') : strings.t('Suspend User', 'إيقاف المستخدم'),
      message: isSuspended
          ? strings.t(
              'Restore active access for ${user['fullName']}?',
              'استعادة الصلاحية النشطة للمستخدم ${user['fullName']}؟',
            )
          : strings.t(
              'Revoke active sessions & suspend ${user['fullName']}?',
              'إلغاء الجلسات النشطة وإيقاف ${user['fullName']}؟',
            ),
      confirmLabel: isSuspended ? strings.t('Activate', 'تفعيل') : strings.t('Suspend', 'إيقاف'),
      isDanger: !isSuspended,
    );
    if (!confirmed || !mounted) return;

    try {
      await ref.read(dioProvider).patch('/users/${user['id']}', data: {
        'status': nextStatus,
        if (currentStatus == 'LOCKED') 'unlock': true,
      });
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('User updated to $nextStatus', 'تم تحديث حالة المستخدم إلى $nextStatus'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  Future<void> _openResetPasswordDialog(Map<String, dynamic> user) async {
    final strings = ErpStrings.of(context);
    final pwdCtrl = TextEditingController(text: 'TempReset@123');
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Reset Password: ${user['username']}', 'إعادة تعيين كلمة المرور: ${user['username']}'),
      subtitle: strings.t(
        'User will be required to change password at next sign-in',
        'سيُطلب من المستخدم تغيير كلمة المرور عند تسجيل الدخول التالي',
      ),
      maxWidth: 420,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(
              label: strings.t('Temporary Password *', 'كلمة المرور المؤقتة *'),
              controller: pwdCtrl,
              obscureText: true,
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
                  label: strings.t('Reset Password', 'إعادة تعيين كلمة المرور'),
                  isLoading: saving,
                  onPressed: saving
                      ? null
                      : () async {
                          if (pwdCtrl.text.length < 8) return;
                          setModalState(() => saving = true);
                          try {
                            await ref
                                .read(dioProvider)
                                .post('/users/${user['id']}/reset-password', data: {
                              'temporaryPassword': pwdCtrl.text,
                              'mustChangePassword': true,
                            });
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            _refreshAll();
                            if (mounted) {
                              ErpToast.show(
                                context,
                                strings.t('Password reset successfully', 'تمت إعادة تعيين كلمة المرور بنجاح'),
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

  Future<void> _openCreateRoleDialog() async {
    final strings = ErpStrings.of(context);
    final permissions = await ref.read(adminPermissionsProvider.future);
    if (!mounted) return;

    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final selectedCodes = <String>{};
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Create Custom RBAC Role', 'إنشاء دور صلاحيات مخصص'),
      subtitle: strings.t('Select specific module permissions for this tenant role', 'اختر صلاحيات الوحدات المحددة لهذا الدور'),
      maxWidth: 520,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(
              label: strings.t('Role Name *', 'اسم الدور *'),
              controller: nameCtrl,
              hintText: strings.t('Shift Supervisor', 'مشرف وردية'),
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(label: strings.t('Description', 'الوصف'), controller: descCtrl),
            const SizedBox(height: ErpSpacing.sm),
            Text(
              strings.t('Permissions (${selectedCodes.length} selected)', 'الصلاحيات (تم تحديد ${selectedCodes.length})'),
              style: ErpTypography.h3(ctx),
            ),
            const SizedBox(height: ErpSpacing.xs),
            SizedBox(
              height: 220,
              child: ListView(
                children: [
                  for (final p in permissions)
                    CheckboxListTile(
                      dense: true,
                      value: selectedCodes.contains(p['code']),
                      title: Text(
                        _localizedPermissionDesc(
                          p['code']?.toString() ?? '',
                          p['description']?.toString() ?? p['code']?.toString() ?? '',
                          strings,
                        ),
                        style: ErpTypography.body(ctx),
                      ),
                      subtitle: Text(
                        '${_localizedModule(p['module']?.toString() ?? '', strings)} • ${p['code'] ?? ''}',
                        style: ErpTypography.micro(ctx),
                      ),
                      onChanged: (checked) {
                        setModalState(() {
                          final code = p['code']?.toString() ?? '';
                          if (checked == true) {
                            selectedCodes.add(code);
                          } else {
                            selectedCodes.remove(code);
                          }
                        });
                      },
                    ),
                ],
              ),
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
                  label: strings.t('Create Role', 'إنشاء الدور'),
                  isLoading: saving,
                  onPressed: saving
                      ? null
                      : () async {
                          if (nameCtrl.text.trim().isEmpty || selectedCodes.isEmpty) {
                            ErpToast.show(
                              context,
                              strings.t(
                                'Enter a role name and pick >= 1 permission',
                                'أدخل اسم الدور واختر صلاحية واحدة على الأقل',
                              ),
                              tone: ErpBadgeTone.warning,
                            );
                            return;
                          }
                          setModalState(() => saving = true);
                          try {
                            await ref.read(dioProvider).post('/roles', data: {
                              'name': nameCtrl.text.trim(),
                              if (descCtrl.text.trim().isNotEmpty)
                                'description': descCtrl.text.trim(),
                              'permissionCodes': selectedCodes.toList(),
                            });
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            _refreshAll();
                            if (mounted) {
                              ErpToast.show(
                                context,
                                strings.t('Role created', 'تم إنشاء الدور بنجاح'),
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

  Future<void> _deleteRole(Map<String, dynamic> role) async {
    final strings = ErpStrings.of(context);
    final confirmed = await showErpConfirmDialog(
      context: context,
      title: strings.t('Delete Role', 'حذف الدور'),
      message: strings.t(
        'Delete custom role "${role['name']}"? Only unassigned roles can be deleted.',
        'حذف الدور المخصص "${role['name']}"؟ يمكن حذف الأدوار غير المسندة فقط.',
      ),
      confirmLabel: strings.t('Delete', 'حذف'),
      isDanger: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await ref.read(dioProvider).delete('/roles/${role['id']}');
      _refreshAll();
      if (mounted) ErpToast.show(context, strings.t('Role deleted', 'تم حذف الدور'), tone: ErpBadgeTone.success);
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final usersAsync = ref.watch(adminUsersProvider);
    final rolesAsync = ref.watch(adminRolesProvider);
    final logsAsync = ref.watch(adminAuditLogsProvider);

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          ErpSectionHeader(
            title: strings.t('Users, Roles & Audit Logs', 'المستخدمون والأدوار وسجل التدقيق'),
            subtitle: strings.t(
              'Tenant access control, RBAC permission matrix & compliance audit trail',
              'التحكم في وصول المنشأة، مصفوفة الصلاحيات وسجل تدقيق الامتثال',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              runSpacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  icon: Icons.refresh_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: _refreshAll,
                ),
                ErpButton(
                  label: strings.t('New Role', 'دور جديد'),
                  icon: Icons.admin_panel_settings_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: _openCreateRoleDialog,
                ),
                ErpButton(
                  label: strings.t('New User', 'مستخدم جديد'),
                  icon: Icons.person_add_outlined,
                  onPressed: _openCreateUserDialog,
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
                Tab(text: strings.t('Users', 'المستخدمون')),
                Tab(text: strings.t('Roles & Permissions', 'الأدوار والصلاحيات')),
                Tab(text: strings.t('Audit Logs', 'سجل التدقيق')),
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
                usersAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Failed to load users', 'تعذر تحميل المستخدمين'),
                    message: _errMsg(e),
                    onRetry: _refreshAll,
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      searchHint: strings.t('Search users by name or username...', 'ابحث عن المستخدمين بالاسم أو اسم المستخدم...'),
                      searchFilter: (r, q) =>
                          (r['fullName'] ?? '').toString().toLowerCase().contains(q) ||
                          (r['username'] ?? '').toString().toLowerCase().contains(q),
                      columns: [
                        ErpColumn(
                          label: strings.t('User', 'المستخدم'),
                          cellBuilder: (r) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r['fullName']?.toString() ?? '', style: ErpTypography.h3(context)),
                              Text('@${r['username'] ?? ''}', style: ErpTypography.caption(context)),
                            ],
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Role', 'الدور'),
                          cellBuilder: (r) => ErpBadge(
                            label: ((r['role'] as Map?)?['name'] ?? strings.t('Role', 'دور')).toString(),
                            tone: ErpBadgeTone.info,
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Status', 'الحالة'),
                          cellBuilder: (r) {
                            final st = r['status']?.toString() ?? 'ACTIVE';
                            return ErpBadge(
                              label: st,
                              tone: st == 'ACTIVE'
                                  ? ErpBadgeTone.success
                                  : st == 'SUSPENDED'
                                      ? ErpBadgeTone.danger
                                      : ErpBadgeTone.warning,
                            );
                          },
                        ),
                        ErpColumn(
                          label: strings.t('Actions', 'الإجراءات'),
                          cellBuilder: (r) => Wrap(
                            spacing: 6,
                            children: [
                              ErpButton(
                                label: r['status'] == 'SUSPENDED'
                                    ? strings.t('Activate', 'تفعيل')
                                    : strings.t('Suspend', 'إيقاف'),
                                variant: ErpButtonVariant.ghost,
                                onPressed: () => _toggleUserStatus(r),
                              ),
                              ErpButton(
                                label: strings.t('Reset PWD', 'إعادة تعيين كلمة المرور'),
                                variant: ErpButtonVariant.ghost,
                                onPressed: () => _openResetPasswordDialog(r),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                rolesAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Failed to load roles', 'تعذر تحميل الأدوار'),
                    message: _errMsg(e),
                    onRetry: _refreshAll,
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      columns: [
                        ErpColumn(
                          label: strings.t('Role Name', 'اسم الدور'),
                          cellBuilder: (r) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r['name']?.toString() ?? '', style: ErpTypography.h3(context)),
                              Text(r['code']?.toString() ?? '', style: ErpTypography.micro(context)),
                            ],
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Type', 'النوع'),
                          cellBuilder: (r) => ErpBadge(
                            label: r['isSystem'] == true
                                ? strings.t('SYSTEM', 'نظام')
                                : strings.t('CUSTOM', 'مخصص'),
                            tone: r['isSystem'] == true ? ErpBadgeTone.neutral : ErpBadgeTone.primary,
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Permissions', 'الصلاحيات'),
                          cellBuilder: (r) {
                            final perms = (r['permissions'] as List<dynamic>? ?? []);
                            return Text(
                              strings.t('${perms.length} granted', '${perms.length} ممنوحة'),
                              style: ErpTypography.body(context),
                            );
                          },
                        ),
                        ErpColumn(
                          label: strings.t('Action', 'الإجراء'),
                          cellBuilder: (r) => r['isSystem'] == true
                              ? Text(strings.t('Protected', 'محمي'), style: ErpTypography.caption(context))
                              : ErpButton(
                                  label: strings.t('Delete', 'حذف'),
                                  variant: ErpButtonVariant.danger,
                                  onPressed: () => _deleteRole(r),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                logsAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Failed to load audit logs', 'تعذر تحميل سجل التدقيق'),
                    message: _errMsg(e),
                    onRetry: _refreshAll,
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t('No audit log entries found', 'لا توجد سجلات تدقيق'),
                      searchHint: strings.t('Search by action, entity type, or actor...', 'ابحث بالإجراء أو نوع الكيان أو المنفذ...'),
                      searchFilter: (r, q) =>
                          (r['action'] ?? '').toString().toLowerCase().contains(q) ||
                          (r['entityType'] ?? '').toString().toLowerCase().contains(q) ||
                          (((r['user'] as Map?)?['username']) ?? '')
                              .toString()
                              .toLowerCase()
                              .contains(q),
                      columns: [
                        ErpColumn(
                          label: strings.t('Action', 'الإجراء'),
                          cellBuilder: (r) => ErpBadge(
                            label: r['action']?.toString() ?? strings.t('ACTION', 'إجراء'),
                            tone: ErpBadgeTone.primary,
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Entity', 'الكيان'),
                          cellBuilder: (r) => Text(
                            '${r['entityType'] ?? ''}\n${r['entityId'] ?? ''}',
                            style: ErpTypography.caption(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Actor & IP', 'المنفذ وعنوان IP'),
                          cellBuilder: (r) => Text(
                            '${(r['user'] as Map?)?['fullName'] ?? strings.t('System', 'النظام')} • ${r['ipAddress'] ?? '—'}',
                            style: ErpTypography.body(context),
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('Timestamp', 'الوقت والتاريخ'),
                          cellBuilder: (r) => Text(
                            r['createdAt']?.toString().replaceFirst('T', ' ').split('.').first ??
                                '—',
                            style: ErpTypography.caption(context),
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
