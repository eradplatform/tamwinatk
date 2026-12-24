import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../core/sync/supabase_sync_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../customers/presentation/customers_screen.dart';
import '../../dashboard/presentation/dashboard_provider.dart';
import '../../products/presentation/catalog_provider.dart';
import '../../sales/presentation/sales_providers.dart';

/// Fetches registered client terminals from GET /devices.
final registeredDevicesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/devices');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches server-side quarantined sync conflicts from GET /sync/conflicts.
final syncConflictsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/sync/conflicts');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// Fetches recent PUSH/PULL sync logs from GET /sync/logs.
final syncLogsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.watch(dioProvider);
  final res = await dio.get('/sync/logs');
  return (res.data as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

/// 3-Tab Offline Synchronization, Conflict Resolution Center & Devices Screen.
class SyncMonitorScreen extends ConsumerStatefulWidget {
  final int initialIndex;

  const SyncMonitorScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<SyncMonitorScreen> createState() => _SyncMonitorScreenState();
}

class _SyncMonitorScreenState extends ConsumerState<SyncMonitorScreen>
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
  void didUpdateWidget(covariant SyncMonitorScreen oldWidget) {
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
    ref.invalidate(registeredDevicesProvider);
    ref.invalidate(syncConflictsProvider);
    ref.invalidate(syncLogsProvider);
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

  Future<void> _openRegisterDeviceDialog() async {
    final strings = ErpStrings.of(context);
    final workspace = await ref.read(workspaceInfoProvider.future);
    if (!mounted || workspace.branches.isEmpty) return;

    final nameCtrl = TextEditingController(text: 'POS Counter ${DateTime.now().minute}');
    String branchId = workspace.branches.first.id;
    String platform = 'WEB';
    String mode = 'CLOUD';
    bool saving = false;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Register POS / ERP Terminal', 'تسجيل جهاز نقطة بيع'),
      subtitle: strings.t(
        'Enforces active subscription device quota on backend',
        'يطبق حد الأجهزة المسموح في الاشتراك',
      ),
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpTextField(label: strings.t('Device Name', 'اسم الجهاز'), controller: nameCtrl),
            const SizedBox(height: ErpSpacing.sm),
            ErpDropdown<String>(
              label: strings.t('Branch', 'الفرع'),
              value: branchId,
              items: workspace.branches
                  .map((b) => DropdownMenuItem(value: b.id, child: Text(b.name)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setModalState(() => branchId = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: ErpDropdown<String>(
                    label: strings.t('Platform', 'المنصة'),
                    value: platform,
                    items: const [
                      DropdownMenuItem(value: 'WEB', child: Text('WEB')),
                      DropdownMenuItem(value: 'WINDOWS', child: Text('WINDOWS')),
                      DropdownMenuItem(value: 'ANDROID', child: Text('ANDROID')),
                      DropdownMenuItem(value: 'IOS', child: Text('IOS')),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => platform = v);
                    },
                  ),
                ),
                const SizedBox(width: ErpSpacing.sm),
                Expanded(
                  child: ErpDropdown<String>(
                    label: strings.t('Mode', 'الوضع'),
                    value: mode,
                    items: const [
                      DropdownMenuItem(value: 'CLOUD', child: Text('CLOUD')),
                      DropdownMenuItem(value: 'LOCAL', child: Text('LOCAL')),
                      DropdownMenuItem(value: 'HYBRID', child: Text('HYBRID')),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => mode = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: strings.t('Cancel', 'إلغاء'),
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: strings.t('Register Device', 'تسجيل الجهاز'),
                  isLoading: saving,
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) return;
                    setModalState(() => saving = true);
                    try {
                      final res = await ref.read(dioProvider).post('/devices/register', data: {
                        'branchId': branchId,
                        'deviceName': nameCtrl.text.trim(),
                        'platform': platform,
                        'operatingMode': mode,
                      });
                      final dev = res.data as Map<String, dynamic>;
                      ref.read(syncStatusProvider.notifier).setRegisteredDevice(dev['id'].toString());
                      _refreshAll();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) {
                        ErpToast.show(
                          context,
                          strings.t('Terminal registered', 'تم تسجيل الجهاز بنجاح'),
                          tone: ErpBadgeTone.success,
                        );
                      }
                    } catch (e) {
                      setModalState(() => saving = false);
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

  Future<void> _resolveConflict(Map<String, dynamic> conflict, String action) async {
    final strings = ErpStrings.of(context);
    if (action == 'DISCARD') {
      final ok = await showErpConfirmDialog(
        context: context,
        title: strings.t('Discard & Tombstone', 'تجاهل التعارض'),
        message: strings.t(
          'Record a DeletedKey tombstone for ${conflict['idempotencyKey']}?',
          'هل تريد تجاهل العملية ${conflict['idempotencyKey']}؟',
        ),
        confirmLabel: strings.t('Discard', 'تجاهل'),
        isDanger: true,
      );
      if (!ok || !mounted) return;
    }

    try {
      await ref.read(dioProvider).post(
        '/sync/conflicts/${conflict['id']}/resolve',
        data: {'action': action},
      );
      _refreshAll();
      if (mounted) {
        ErpToast.show(
          context,
          strings.t('Conflict resolved ($action)', 'تمت معالجة التعارض ($action)'),
          tone: ErpBadgeTone.success,
        );
      }
    } catch (e) {
      if (mounted) ErpToast.show(context, _errMsg(e), tone: ErpBadgeTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final sync = ref.watch(syncStatusProvider);
    final devicesAsync = ref.watch(registeredDevicesProvider);
    final conflictsAsync = ref.watch(syncConflictsProvider);
    final logsAsync = ref.watch(syncLogsProvider);

    final devices = devicesAsync.valueOrNull ?? [];
    final conflicts = conflictsAsync.valueOrNull ?? [];
    final openConflicts = conflicts.where((c) => c['status'] == 'OPEN').length;

    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          ErpSectionHeader(
            title: strings.t('Offline Sync, Conflicts & Devices', 'المزامنة والتعارضات والأجهزة'),
            subtitle: strings.t(
              'Idempotent Drift outbox replay, DeletedKey tombstones & hybrid conflict resolution',
              'مزامنة البيانات المحلية وحل التعارضات وإدارة الأجهزة المسجلة',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              children: [
                ErpButton(
                  label: sync.simulatedOffline
                      ? strings.t('Go Online', 'العودة للاتصال')
                      : strings.t('Simulate Offline', 'محاكاة الانقطاع'),
                  variant: ErpButtonVariant.secondary,
                  icon: sync.simulatedOffline ? Icons.wifi : Icons.wifi_off,
                  onPressed: () => ref.read(syncStatusProvider.notifier).toggleSimulatedOffline(),
                ),
                ErpButton(
                  label: strings.t('Register Device', 'تسجيل جهاز'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.devices_outlined,
                  onPressed: _openRegisterDeviceDialog,
                ),
                ErpButton(
                  label: strings.t('Backup to Cloud', 'نسخ احتياطي للسحابة'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.cloud_upload_outlined,
                  onPressed: () async {
                    try {
                      final count = await SupabaseSyncService.instance.backupAllLocalToCloud();
                      await ref.read(syncStatusProvider.notifier).triggerManualSync();
                      _refreshAll();
                      if (context.mounted) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Backed up $count records to cloud',
                            'تم نسخ $count سجل احتياطياً للسحابة',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ErpToast.show(
                          context,
                          SupabaseSyncService.instance.extractError(e),
                          tone: ErpBadgeTone.danger,
                        );
                      }
                    }
                  },
                ),
                ErpButton(
                  label: strings.t('Restore Data', 'استعادة البيانات'),
                  variant: ErpButtonVariant.secondary,
                  icon: Icons.cloud_download_outlined,
                  onPressed: () async {
                    final ok = await showErpConfirmDialog(
                      context: context,
                      title: strings.t('Restore from Cloud', 'استعادة البيانات من السحابة'),
                      message: strings.t(
                        'Download all saved products, categories, customers, and invoices from Supabase to this device?',
                        'هل تريد استعادة جميع المنتجات والتصنيفات والعملاء والفواتير المحفوظة من السحابة إلى هذا الجهاز؟',
                      ),
                      confirmLabel: strings.t('Restore Now', 'استعادة الآن'),
                    );
                    if (!ok || !context.mounted) return;
                    try {
                      final counts = await SupabaseSyncService.instance.restoreAllFromCloud();
                      ref.invalidate(productsProvider);
                      ref.invalidate(categoriesProvider);
                      ref.invalidate(customersDirectoryProvider);
                      ref.invalidate(salesInvoicesProvider);
                      ref.invalidate(dashboardAnalyticsProvider);
                      _refreshAll();
                      if (context.mounted) {
                        ErpToast.show(
                          context,
                          strings.t(
                            'Restored ${counts['products']} products, ${counts['customers']} customers, ${counts['invoices']} invoices',
                            'تمت استعادة ${counts['products']} منتج، ${counts['customers']} عميل، ${counts['invoices']} فاتورة',
                          ),
                          tone: ErpBadgeTone.success,
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ErpToast.show(
                          context,
                          SupabaseSyncService.instance.extractError(e),
                          tone: ErpBadgeTone.danger,
                        );
                      }
                    }
                  },
                ),
                ErpButton(
                  label: strings.t('Sync Now', 'مزامنة الآن'),
                  icon: Icons.sync,
                  onPressed: () async {
                    await ref.read(syncStatusProvider.notifier).triggerManualSync();
                    _refreshAll();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 900 ? 4 : 2;
              final w = (c.maxWidth - (cols - 1) * ErpSpacing.sm) / cols;
              return Wrap(
                spacing: ErpSpacing.sm,
                runSpacing: ErpSpacing.sm,
                children: [
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Connection State', 'حالة الاتصال'),
                      value: sync.connectionState == SyncConnectionState.online
                          ? strings.t('ONLINE', 'متصل')
                          : strings.t('OFFLINE', 'غير متصل'),
                      icon: Icons.wifi,
                      iconColor: sync.connectionState == SyncConnectionState.online
                          ? ErpColors.success
                          : ErpColors.danger,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Local Outbox Queue', 'العمليات المعلقة'),
                      value: '${sync.pendingCount}',
                      icon: Icons.outbox,
                      iconColor: ErpColors.warning,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Open Conflicts', 'التعارضات المفتوحة'),
                      value: '${openConflicts + sync.conflictCount}',
                      icon: Icons.report_problem_outlined,
                      iconColor: ErpColors.danger,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: ErpKpiCard(
                      label: strings.t('Registered Devices', 'الأجهزة المسجلة'),
                      value: '${devices.length}',
                      icon: Icons.devices,
                      iconColor: ErpColors.info,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.sm),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(icon: const Icon(Icons.sync, size: 18), text: strings.t('Sync & Outbox', 'المزامنة والصادر')),
                Tab(icon: const Icon(Icons.report_problem_outlined, size: 18), text: strings.t('Conflict Center', 'مركز التعارضات')),
                Tab(icon: const Icon(Icons.devices, size: 18), text: strings.t('Devices', 'الأجهزة')),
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
                // Tab 1: Local Outbox + Server SyncLogs
                SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.t(
                          'Local Client Outbox (${sync.outboxItems.length})',
                          'صندوق الصادر المحلي (${sync.outboxItems.length})',
                        ),
                        style: ErpTypography.h3(context),
                      ),
                      const SizedBox(height: ErpSpacing.xs),
                      ErpDataTable<OfflineOutboxItem>(
                        rows: sync.outboxItems,
                        emptyTitle: strings.t('Local outbox queue is clean', 'لا توجد عمليات معلقة'),
                        columns: [
                          ErpColumn(label: strings.t('TYPE', 'النوع'), cellBuilder: (i) => Text(i.entityType, style: ErpTypography.h3(context))),
                          ErpColumn(label: strings.t('KEY', 'المفتاح'), cellBuilder: (i) => Text(i.idempotencyKey, style: ErpTypography.tabular(context))),
                          ErpColumn(
                            label: strings.t('STATUS', 'الحالة'),
                            cellBuilder: (i) => ErpBadge(
                              label: i.status,
                              tone: i.status == 'FAILED_PERMANENT'
                                  ? ErpBadgeTone.danger
                                  : (i.status == 'PENDING' ? ErpBadgeTone.warning : ErpBadgeTone.info),
                            ),
                          ),
                          ErpColumn(label: strings.t('RETRIES', 'المحاولات'), numeric: true, cellBuilder: (i) => Text('${i.retryCount}')),
                          ErpColumn(label: strings.t('ERROR', 'الخطأ'), cellBuilder: (i) => Text(i.lastError ?? '-')),
                        ],
                      ),
                      const SizedBox(height: ErpSpacing.md),
                      Text(strings.t('Server Sync History', 'سجل المزامنة'), style: ErpTypography.h3(context)),
                      const SizedBox(height: ErpSpacing.xs),
                      logsAsync.when(
                        loading: () => const ErpLoadingState(),
                        error: (e, _) => ErpErrorState(
                          title: strings.t('Sync Logs', 'سجل المزامنة'),
                          message: _errMsg(e),
                          onRetry: () => ref.invalidate(syncLogsProvider),
                        ),
                        data: (rows) => ErpDataTable<Map<String, dynamic>>(
                          rows: rows,
                          emptyTitle: strings.t('No sync cycles recorded yet', 'لا توجد عمليات مزامنة مسجلة'),
                          columns: [
                            ErpColumn(
                              label: strings.t('DEVICE', 'الجهاز'),
                              cellBuilder: (r) => Text((r['device'] as Map?)?['deviceName']?.toString() ?? r['deviceId'].toString()),
                            ),
                            ErpColumn(label: strings.t('DIRECTION', 'الاتجاه'), cellBuilder: (r) => ErpBadge(label: r['direction']?.toString() ?? '', tone: ErpBadgeTone.info)),
                            ErpColumn(label: strings.t('ITEMS', 'العناصر'), numeric: true, cellBuilder: (r) => Text('${r['itemCount'] ?? 0}')),
                            ErpColumn(
                              label: strings.t('STATUS', 'الحالة'),
                              cellBuilder: (r) => ErpBadge(
                                label: r['status']?.toString() ?? '',
                                tone: r['status'] == 'SUCCESS' ? ErpBadgeTone.success : ErpBadgeTone.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Tab 2: Conflict Resolution Center
                conflictsAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Sync Conflicts', 'تعارضات المزامنة'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(syncConflictsProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t('No quarantined sync conflicts', 'لا توجد تعارضات مزامنة'),
                      columns: [
                        ErpColumn(label: strings.t('ENTITY', 'الكيان'), cellBuilder: (r) => Text(r['entityType']?.toString() ?? '', style: ErpTypography.h3(context))),
                        ErpColumn(label: strings.t('ERROR CODE', 'رمز الخطأ'), cellBuilder: (r) => ErpBadge(label: r['errorCode']?.toString() ?? '', tone: ErpBadgeTone.danger)),
                        ErpColumn(label: strings.t('DETAILS', 'التفاصيل'), cellBuilder: (r) => Text(r['errorMessage']?.toString() ?? '')),
                        ErpColumn(
                          label: strings.t('STATUS', 'الحالة'),
                          cellBuilder: (r) => ErpBadge(
                            label: r['status']?.toString() ?? 'OPEN',
                            tone: r['status'] == 'OPEN' ? ErpBadgeTone.warning : ErpBadgeTone.success,
                          ),
                        ),
                        ErpColumn(
                          label: strings.t('RESOLVE', 'المعالجة'),
                          cellBuilder: (r) {
                            if (r['status'] != 'OPEN') {
                              return Text(r['resolutionNotes']?.toString() ?? '-', style: ErpTypography.caption(context));
                            }
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ErpButton(
                                  label: strings.t('Retry', 'إعادة المحاولة'),
                                  onPressed: () => _resolveConflict(r, 'RETRY'),
                                ),
                                const SizedBox(width: 6),
                                ErpButton(
                                  label: strings.t('Accept Server', 'اعتماد الخادم'),
                                  variant: ErpButtonVariant.secondary,
                                  onPressed: () => _resolveConflict(r, 'ACCEPT_SERVER'),
                                ),
                                const SizedBox(width: 6),
                                ErpButton(
                                  label: strings.t('Discard', 'تجاهل'),
                                  variant: ErpButtonVariant.danger,
                                  onPressed: () => _resolveConflict(r, 'DISCARD'),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                // Tab 3: Registered Terminals
                devicesAsync.when(
                  loading: () => const ErpLoadingState(),
                  error: (e, _) => ErpErrorState(
                    title: strings.t('Registered Devices', 'الأجهزة المسجلة'),
                    message: _errMsg(e),
                    onRetry: () => ref.invalidate(registeredDevicesProvider),
                  ),
                  data: (rows) => SingleChildScrollView(
                    child: ErpDataTable<Map<String, dynamic>>(
                      rows: rows,
                      emptyTitle: strings.t('No POS or ERP devices registered', 'لا توجد أجهزة مسجلة'),
                      columns: [
                        ErpColumn(label: strings.t('DEVICE NAME', 'اسم الجهاز'), cellBuilder: (r) => Text(r['deviceName']?.toString() ?? '', style: ErpTypography.h3(context))),
                        ErpColumn(label: strings.t('PLATFORM', 'المنصة'), cellBuilder: (r) => ErpBadge(label: r['platform']?.toString() ?? '', tone: ErpBadgeTone.info)),
                        ErpColumn(label: strings.t('MODE', 'الوضع'), cellBuilder: (r) => ErpBadge(label: r['operatingMode']?.toString() ?? 'CLOUD', tone: ErpBadgeTone.primary)),
                        ErpColumn(label: strings.t('LAST SYNC', 'آخر مزامنة'), cellBuilder: (r) => Text(r['lastSyncAt']?.toString() ?? strings.t('Never', 'لم تتم'))),
                        ErpColumn(
                          label: strings.t('ACTIVE', 'الحالة'),
                          cellBuilder: (r) => ErpBadge(
                            label: r['isActive'] == true ? strings.t('Active', 'نشط') : strings.t('Disabled', 'معطل'),
                            tone: r['isActive'] == true ? ErpBadgeTone.success : ErpBadgeTone.danger,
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
