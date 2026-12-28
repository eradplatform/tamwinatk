import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class _AdminPermDef {
  final String key;
  final String en;
  final String ar;
  const _AdminPermDef(this.key, this.en, this.ar);
}

const List<_AdminPermDef> _allPlatformPerms = [
  _AdminPermDef('platform.dashboard', 'View Platform Dashboard', 'عرض لوحة تحكم المنصة'),
  _AdminPermDef('platform.registrations.view', 'View Registrations', 'عرض طلبات التسجيل'),
  _AdminPermDef('platform.registrations.manage', 'Approve / Reject Registrations', 'قبول ورفض طلبات التسجيل'),
  _AdminPermDef('platform.customers.view', 'View Platform Customers', 'عرض عملاء المنصة'),
  _AdminPermDef('platform.customers.manage', 'Manage Customers & Activation Codes', 'إدارة العملاء وتوليد رموز التفعيل'),
  _AdminPermDef('platform.plans.view', 'View Plans & Pricing', 'عرض الباقات والأسعار'),
  _AdminPermDef('platform.plans.manage', 'Create & Edit Plans', 'إنشاء وتعديل الباقات والأسعار'),
  _AdminPermDef('platform.subscriptions.view', 'View Subscriptions', 'عرض الاشتراكات'),
  _AdminPermDef('platform.subscriptions.manage', 'Assign, Renew & Suspend Subscriptions', 'تعيين وتجديد وتعليق الاشتراكات'),
  _AdminPermDef('platform.payments.view', 'View Payments', 'عرض المدفوعات'),
  _AdminPermDef('platform.payments.manage', 'Record Payments', 'تسجيل المدفوعات'),
  _AdminPermDef('platform.devices.view', 'View Devices & Licenses', 'عرض الأجهزة والتراخيص'),
  _AdminPermDef('platform.devices.manage', 'Revoke Devices & Licenses', 'إلغاء الأجهزة والتراخيص'),
  _AdminPermDef('platform.audit_logs.view', 'View Audit Logs', 'عرض سجل التدقيق'),
  _AdminPermDef('platform.admins.manage', 'Manage Platform Admins & Permissions', 'إدارة مستخدمي لوحة التحكم وصلاحياتهم'),
];

class PlatformAdminsScreen extends ConsumerStatefulWidget {
  const PlatformAdminsScreen({super.key});

  @override
  ConsumerState<PlatformAdminsScreen> createState() =>
      _PlatformAdminsScreenState();
}

class _PlatformAdminsScreenState extends ConsumerState<PlatformAdminsScreen> {
  String _search = '';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await callSaasAdmin(
        ref,
        'list_admins',
        const {},
        forceRefresh,
      ) as Map<String, dynamic>;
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

  String _roleLabel(String role, ErpStrings strings) {
    switch (role.toUpperCase()) {
      case 'SUPER_ADMIN':
        return strings.t('Super Admin', 'مدير عام');
      case 'SUPPORT':
        return strings.t('Support & Activation', 'دعم فني وتفعيل');
      case 'FINANCE':
        return strings.t('Finance', 'مالية وتحصيل');
      case 'VIEWER':
        return strings.t('Viewer', 'مراقب فقط');
      default:
        return strings.t('Custom', 'مخصص');
    }
  }

  List<String> _presetPerms(String role) {
    switch (role) {
      case 'SUPER_ADMIN':
        return const ['*'];
      case 'SUPPORT':
        return const [
          'platform.dashboard',
          'platform.registrations.manage',
          'platform.customers.manage',
          'platform.subscriptions.view',
          'platform.devices.manage',
        ];
      case 'FINANCE':
        return const [
          'platform.dashboard',
          'platform.customers.view',
          'platform.plans.view',
          'platform.subscriptions.manage',
          'platform.payments.manage',
        ];
      case 'VIEWER':
        return const [
          'platform.dashboard',
          'platform.registrations.view',
          'platform.customers.view',
          'platform.plans.view',
          'platform.subscriptions.view',
          'platform.payments.view',
          'platform.devices.view',
          'platform.audit_logs.view',
        ];
      default:
        return const ['platform.dashboard'];
    }
  }

  Future<void> _openEditor({Map<String, dynamic>? existing}) async {
    final strings = ErpStrings.of(context);
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: existing?['full_name']?.toString() ?? '',
    );
    final emailCtrl = TextEditingController(
      text: existing?['email']?.toString() ?? '',
    );
    final passCtrl = TextEditingController();

    String roleName = (existing?['role_name'] ?? 'SUPPORT').toString();
    bool isActive = existing?['is_active'] != false;
    final rawPerms = (existing?['permissions'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
    final selectedPerms = <String>{
      if (isEdit) ...rawPerms else ..._presetPerms(roleName),
    };
    bool saving = false;
    String? modalErr;

    final saved = await showErpDialog<bool>(
      context: context,
      title: isEdit
          ? strings.t('Edit Platform Admin', 'تعديل مستخدم لوحة التحكم')
          : strings.t('Add Platform Admin', 'إضافة مستخدم للوحة التحكم'),
      maxWidth: 640,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isAll = selectedPerms.contains('*');
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (modalErr != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ErpColors.danger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      modalErr!,
                      style: const TextStyle(color: ErpColors.danger),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ErpTextField(
                        label: strings.t('Full Name *', 'الاسم الكامل *'),
                        controller: nameCtrl,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ErpTextField(
                        label: strings.t('Email *', 'البريد الإلكتروني *'),
                        controller: emailCtrl,
                        enabled: !isEdit,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ErpTextField(
                        label: isEdit
                            ? strings.t(
                                'New Password (optional)',
                                'كلمة مرور جديدة (اختياري)',
                              )
                            : strings.t(
                                'Password (min 8 chars) *',
                                'كلمة المرور (8 أحرف على الأقل) *',
                              ),
                        controller: passCtrl,
                        obscureText: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: ['SUPER_ADMIN', 'SUPPORT', 'FINANCE', 'VIEWER', 'CUSTOM']
                                .contains(roleName)
                            ? roleName
                            : 'CUSTOM',
                        decoration: InputDecoration(
                          labelText: strings.t('Role Template', 'قالب الدور'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'SUPER_ADMIN',
                            child: Text(strings.t('Super Admin (*)', 'مدير عام (كامل الصلاحيات)')),
                          ),
                          DropdownMenuItem(
                            value: 'SUPPORT',
                            child: Text(strings.t('Support & Activation', 'دعم فني وتفعيل')),
                          ),
                          DropdownMenuItem(
                            value: 'FINANCE',
                            child: Text(strings.t('Finance', 'مالية وتحصيل')),
                          ),
                          DropdownMenuItem(
                            value: 'VIEWER',
                            child: Text(strings.t('Read-only Viewer', 'مراقب فقط')),
                          ),
                          DropdownMenuItem(
                            value: 'CUSTOM',
                            child: Text(strings.t('Custom', 'صلاحيات مخصصة')),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setModalState(() {
                            roleName = v;
                            if (v != 'CUSTOM') {
                              selectedPerms
                                ..clear()
                                ..addAll(_presetPerms(v));
                            } else {
                              selectedPerms.remove('*');
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(strings.t('Account Active', 'الحساب نشط')),
                  value: isActive,
                  onChanged: (v) => setModalState(() => isActive = v),
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      strings.t('Permissions', 'الصلاحيات'),
                      style: ErpTypography.h3(ctx),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setModalState(() {
                          if (isAll) {
                            selectedPerms.clear();
                            roleName = 'CUSTOM';
                          } else {
                            selectedPerms
                              ..clear()
                              ..add('*');
                            roleName = 'SUPER_ADMIN';
                          }
                        });
                      },
                      icon: Icon(
                        isAll ? Icons.check_box : Icons.check_box_outline_blank,
                        size: 18,
                      ),
                      label: Text(
                        strings.t('Full Access (*)', 'كامل الصلاحيات (*)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _allPlatformPerms.map((p) {
                    final checked = isAll || selectedPerms.contains(p.key);
                    return SizedBox(
                      width: 280,
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: checked,
                        title: Text(
                          strings.t(p.en, p.ar),
                          style: ErpTypography.body(ctx),
                        ),
                        onChanged: (v) {
                          setModalState(() {
                            if (isAll) {
                              selectedPerms
                                ..clear()
                                ..addAll(_allPlatformPerms.map((e) => e.key));
                            }
                            if (v == true) {
                              selectedPerms.add(p.key);
                            } else {
                              selectedPerms.remove(p.key);
                            }
                            roleName = 'CUSTOM';
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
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
                      label: saving
                          ? strings.t('Saving...', 'جاري الحفظ...')
                          : strings.t('Save', 'حفظ'),
                      onPressed: saving
                          ? null
                          : () async {
                        if (!isEdit && emailCtrl.text.trim().isEmpty) {
                          setModalState(() => modalErr = strings.t('Email is required', 'البريد الإلكتروني مطلوب'));
                          return;
                        }
                        if (!isEdit && passCtrl.text.length < 8) {
                          setModalState(() => modalErr = strings.t('Password must be at least 8 characters', 'كلمة المرور يجب أن تكون 8 أحرف على الأقل'));
                          return;
                        }
                        if (selectedPerms.isEmpty) {
                          setModalState(() => modalErr = strings.t('Select at least one permission', 'اختر صلاحية واحدة على الأقل'));
                          return;
                        }
                        setModalState(() {
                          saving = true;
                          modalErr = null;
                        });
                        try {
                          if (isEdit) {
                            await callSaasAdmin(ref, 'update_admin', {
                              'authUserId': existing['auth_user_id'],
                              'fullName': nameCtrl.text.trim(),
                              'roleName': roleName,
                              'permissions': selectedPerms.toList(),
                              'isActive': isActive,
                              if (passCtrl.text.isNotEmpty) 'password': passCtrl.text,
                            });
                          } else {
                            await callSaasAdmin(ref, 'create_admin', {
                              'email': emailCtrl.text.trim(),
                              'fullName': nameCtrl.text.trim(),
                              'password': passCtrl.text,
                              'roleName': roleName,
                              'permissions': selectedPerms.toList(),
                              'isActive': isActive,
                            });
                          }
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          setModalState(() {
                            saving = false;
                            modalErr = extractSaasError(e);
                          });
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved == true) {
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Platform admin saved', 'تم حفظ بيانات المستخدم والصلاحيات'),
          tone: ErpBadgeTone.success,
        );
      }
      await _load(forceRefresh: true);
    }
  }

  Future<void> _deleteAdmin(Map<String, dynamic> row) async {
    final strings = ErpStrings.of(context);
    final email = (row['email'] ?? '').toString();
    final ok = await showErpConfirmDialog(
      context: context,
      title: strings.t('Remove Platform Admin', 'إزالة مستخدم لوحة التحكم'),
      message: strings.t(
        'Remove $email from Platform Admin Dashboard?',
        'إزالة $email من صلاحيات لوحة تحكم المنصة؟',
      ),
      confirmLabel: strings.t('Remove', 'إزالة'),
      cancelLabel: strings.t('Cancel', 'إلغاء'),
      isDanger: true,
    );
    if (!ok) return;
    try {
      await callSaasAdmin(ref, 'delete_admin', {
        'authUserId': row['auth_user_id'],
      });
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Admin removed', 'تمت إزالة المستخدم'),
          tone: ErpBadgeTone.success,
        );
      }
      await _load(forceRefresh: true);
    } catch (e) {
      if (mounted) {
        ErpToast.show(context, extractSaasError(e), tone: ErpBadgeTone.danger);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final q = _search.toLowerCase();
    final filtered = q.isEmpty
        ? _items
        : _items.where((r) {
            final hay = '${r['full_name'] ?? ''} ${r['email'] ?? ''} ${r['role_name'] ?? ''}'.toLowerCase();
            return hay.contains(q);
          }).toList();

    final activeCount = _items.where((r) => r['is_active'] != false).length;
    final fullAccessCount = _items.where((r) {
      final p = (r['permissions'] as List<dynamic>? ?? []);
      return p.contains('*');
    }).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.all(ErpSpacing.lg),
          children: [
            PlatformPageHeader(
              title: strings.t('Platform Admins & Permissions', 'مستخدمو لوحة التحكم والصلاحيات'),
              subtitle: strings.t(
                'Add platform staff and control which dashboard sections each user can access',
                'إضافة مشرفين وموظفين للوحة تحكم المنصة وتحديد صلاحيات كل مستخدم بدقة',
              ),
              actions: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  icon: Icons.refresh_rounded,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => _load(forceRefresh: true),
                ),
                ErpButton(
                  label: strings.t('Add Admin User', 'إضافة مستخدم'),
                  icon: Icons.person_add_outlined,
                  onPressed: () => _openEditor(),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            LayoutBuilder(
              builder: (ctx, c) {
                final cols = c.maxWidth >= 760 ? 3 : 1;
                final cardW =
                    (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
                return Wrap(
                  spacing: ErpSpacing.sm,
                  runSpacing: ErpSpacing.sm,
                  children: [
                    SizedBox(
                      width: cardW,
                      child: ErpKpiCard(
                        label: strings.t('Total Admins', 'إجمالي المستخدمين'),
                        value: '${_items.length}',
                        icon: Icons.admin_panel_settings_outlined,
                      ),
                    ),
                    SizedBox(
                      width: cardW,
                      child: ErpKpiCard(
                        label: strings.t('Active', 'النشطون'),
                        value: '$activeCount',
                        icon: Icons.verified_user_outlined,
                        iconColor: ErpColors.success,
                      ),
                    ),
                    SizedBox(
                      width: cardW,
                      child: ErpKpiCard(
                        label: strings.t('Full Access', 'صلاحيات كاملة'),
                        value: '$fullAccessCount',
                        icon: Icons.security_outlined,
                        iconColor: ErpColors.warning,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: ErpSpacing.md),
            SizedBox(
              width: 340,
              child: ErpTextField(
                hintText: strings.t('Search name or email...', 'ابحث بالاسم أو البريد...'),
                prefixIcon: Icons.search,
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
            const SizedBox(height: ErpSpacing.md),
            if (_loading)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (_error != null)
              ErpErrorState(
                title: strings.t('Error loading admins', 'خطأ في تحميل المستخدمين'),
                message: _error!,
                onRetry: () => _load(forceRefresh: true),
              )
            else
              ErpDataTable<Map<String, dynamic>>(
                rows: filtered,
                emptyTitle: strings.t('No platform admins found', 'لا يوجد مستخدمون'),
                columns: [
                  ErpColumn(
                    label: strings.t('USER', 'المستخدم'),
                    cellBuilder: (r) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          (r['full_name']?.toString().trim().isNotEmpty == true)
                              ? r['full_name'].toString()
                              : (r['email'] ?? '').toString(),
                          style: ErpTypography.h3(context),
                        ),
                        Text(
                          (r['email'] ?? '').toString(),
                          style: ErpTypography.caption(context),
                        ),
                      ],
                    ),
                  ),
                  ErpColumn(
                    label: strings.t('ROLE', 'الدور'),
                    cellBuilder: (r) => ErpBadge(
                      label: _roleLabel((r['role_name'] ?? 'SUPER_ADMIN').toString(), strings),
                      tone: ErpBadgeTone.info,
                    ),
                  ),
                  ErpColumn(
                    label: strings.t('PERMISSIONS', 'الصلاحيات'),
                    cellBuilder: (r) {
                      final perms = (r['permissions'] as List<dynamic>? ?? ['*']).map((e) => e.toString()).toList();
                      return Text(
                        perms.contains('*')
                            ? strings.t('All Permissions (*)', 'جميع الصلاحيات (*)')
                            : strings.t('${perms.length} permissions', '${perms.length} صلاحية'),
                        style: ErpTypography.body(context),
                      );
                    },
                  ),
                  ErpColumn(
                    label: strings.t('STATUS', 'الحالة'),
                    cellBuilder: (r) {
                      final active = r['is_active'] != false;
                      return ErpBadge(
                        label: active ? strings.t('Active', 'نشط') : strings.t('Disabled', 'معطّل'),
                        tone: active ? ErpBadgeTone.success : ErpBadgeTone.danger,
                      );
                    },
                  ),
                  ErpColumn(
                    label: strings.t('ACTIONS', 'الإجراءات'),
                    cellBuilder: (r) => Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: strings.t('Edit', 'تعديل'),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () => _openEditor(existing: r),
                        ),
                        IconButton(
                          tooltip: strings.t('Remove', 'إزالة'),
                          icon: const Icon(Icons.delete_outline, size: 18, color: ErpColors.danger),
                          onPressed: () => _deleteAdmin(r),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
