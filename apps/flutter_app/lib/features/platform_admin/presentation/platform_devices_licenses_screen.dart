import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformDevicesScreen extends ConsumerStatefulWidget {
  const PlatformDevicesScreen({super.key});

  @override
  ConsumerState<PlatformDevicesScreen> createState() => _PlatformDevicesScreenState();
}

class _PlatformDevicesScreenState extends ConsumerState<PlatformDevicesScreen> {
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
      final data = await callSaasAdmin(ref, 'list_devices') as Map<String, dynamic>;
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

  Future<void> _revokeDevice(String deviceId, ErpStrings strings) async {
    await callSaasAdmin(ref, 'revoke_device', {'deviceId': deviceId});
    await _load();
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
            title: strings.t('Registered Devices', 'الأجهزة المسجلة'),
            subtitle: strings.t('Authorized tenant devices, platforms, and sync status', 'الأجهزة المعتمدة لكل متجر وحالة الربط والمزامنة'),
            actions: [
              ErpButton(label: strings.t('Refresh', 'تحديث'), icon: Icons.refresh_rounded, variant: ErpButtonVariant.secondary, onPressed: _load),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_error != null)
            ErpErrorState(title: strings.t('Error', 'خطأ'), message: _error!, onRetry: _load)
          else if (_items.isEmpty)
            ErpEmptyState(icon: Icons.devices_outlined, title: strings.t('No devices registered yet', 'لا توجد أجهزة مسجلة'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: _items,
                columns: [
                  ErpColumn(label: strings.t('Store', 'المتجر'), cellBuilder: (r) => Text((r['saas_tenants']?['store_name'] ?? '—').toString())),
                  ErpColumn(label: strings.t('Device', 'الجهاز'), cellBuilder: (r) => Text('${r['device_name']} (${r['platform']})')),
                  ErpColumn(label: strings.t('Device UID', 'المعرف'), cellBuilder: (r) => Text((r['device_uid'] ?? '').toString())),
                  ErpColumn(label: strings.t('Last Sync', 'آخر مزامنة'), cellBuilder: (r) => Text(fmtDateTime(r['last_sync_at']))),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (r) => ErpBadge(label: (r['status'] ?? 'ACTIVE').toString(), tone: r['status'] == 'ACTIVE' ? ErpBadgeTone.success : ErpBadgeTone.danger),
                  ),
                  ErpColumn(
                    label: strings.t('Action', 'إجراء'),
                    cellBuilder: (r) => r['status'] == 'ACTIVE'
                        ? ErpButton(label: strings.t('Revoke', 'إلغاء'), variant: ErpButtonVariant.danger, onPressed: () => _revokeDevice(r['id'].toString(), strings))
                        : const Text('—'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class PlatformLicensesScreen extends ConsumerStatefulWidget {
  const PlatformLicensesScreen({super.key});

  @override
  ConsumerState<PlatformLicensesScreen> createState() => _PlatformLicensesScreenState();
}

class _PlatformLicensesScreenState extends ConsumerState<PlatformLicensesScreen> {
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
      final data = await callSaasAdmin(ref, 'list_licenses') as Map<String, dynamic>;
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

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Offline Licenses', 'التراخيص الرقمية'),
            subtitle: strings.t('Ed25519-signed device licenses (private key remains strictly server-side)', 'التراخيص الموقعة بـ Ed25519 (المفتاح الخاص محفوظ حصراً في الخادم)'),
            actions: [
              ErpButton(label: strings.t('Refresh', 'تحديث'), icon: Icons.refresh_rounded, variant: ErpButtonVariant.secondary, onPressed: _load),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          if (_loading)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_error != null)
            ErpErrorState(title: strings.t('Error', 'خطأ'), message: _error!, onRetry: _load)
          else if (_items.isEmpty)
            ErpEmptyState(icon: Icons.verified_user_outlined, title: strings.t('No licenses issued yet', 'لا توجد تراخيص مصدرة'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: _items,
                columns: [
                  ErpColumn(label: strings.t('Store', 'المتجر'), cellBuilder: (r) => Text((r['saas_tenants']?['store_name'] ?? '—').toString())),
                  ErpColumn(label: strings.t('Device', 'الجهاز'), cellBuilder: (r) => Text((r['saas_devices']?['device_name'] ?? '—').toString())),
                  ErpColumn(label: strings.t('Issued', 'الإصدار'), cellBuilder: (r) => Text(fmtDate(r['issued_at']))),
                  ErpColumn(label: strings.t('Expires', 'الانتهاء'), cellBuilder: (r) => Text(fmtDate(r['expires_at']))),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (r) {
                      final revoked = r['revoked_at'] != null;
                      return ErpBadge(label: revoked ? 'REVOKED' : 'ACTIVE', tone: revoked ? ErpBadgeTone.danger : ErpBadgeTone.success);
                    },
                  ),
                  ErpColumn(
                    label: strings.t('Action', 'إجراء'),
                    cellBuilder: (r) => r['revoked_at'] == null
                        ? ErpButton(
                            label: strings.t('Revoke', 'سحب'),
                            variant: ErpButtonVariant.danger,
                            onPressed: () async {
                              await callSaasAdmin(ref, 'revoke_license', {'licenseId': r['id'].toString()});
                              await _load();
                            },
                          )
                        : const Text('—'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
