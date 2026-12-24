import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/supabase/supabase_client_config.dart';
import 'platform_admin_provider.dart';

class PlatformSettingsScreen extends ConsumerWidget {
  const PlatformSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Platform Settings', 'إعدادات المنصة'),
            subtitle: strings.t(
              'Supabase SaaS Control Plane & Ed25519 Offline Licensing configuration',
              'إعدادات لوحة تحكم Supabase والتراخيص الموقعة بتقنية Ed25519',
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_done_outlined),
                  title: Text(strings.t('Supabase Project URL', 'رابط مشروع Supabase')),
                  subtitle: const Text(SupabaseClientConfig.supabaseUrl),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(strings.t('Ed25519 Public Verification Key', 'مفتاح التحقق العام Ed25519')),
                  subtitle: const Text(
                    SupabaseClientConfig.licensePublicKeySpkiB64,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.approval_outlined),
                  title: Text(strings.t('Registration Workflow', 'سياسة التسجيل')),
                  subtitle: Text(strings.t(
                    'New signups enter PENDING_APPROVAL until approved by a Platform Admin.',
                    'جميع التسجيلات الجديدة تدخل حالة PENDING_APPROVAL حتى موافقة مسؤول المنصة.',
                  )),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PlatformAuditLogsScreen extends ConsumerStatefulWidget {
  const PlatformAuditLogsScreen({super.key});

  @override
  ConsumerState<PlatformAuditLogsScreen> createState() =>
      _PlatformAuditLogsScreenState();
}

class _PlatformAuditLogsScreenState
    extends ConsumerState<PlatformAuditLogsScreen> {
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
      final data =
          await callSaasAdmin(ref, 'list_audit_logs') as Map<String, dynamic>;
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

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final q = _search.toLowerCase();
    final filtered = q.isEmpty
        ? _items
        : _items.where((r) {
            final hay =
                '${r['action']} ${r['entity_type']} ${r['actor_auth_user_id']} ${r['saas_tenants']?['store_name'] ?? ''}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Platform Audit Logs', 'سجل تدقيق المنصة'),
            subtitle: strings.t(
              'All administrator approvals, suspensions, plan changes, and payments',
              'جميع إجراءات الموافقات والإيقاف والباقات والمدفوعات',
            ),
            actions: [
              ErpButton(
                label: strings.t('Refresh', 'تحديث'),
                icon: Icons.refresh_rounded,
                variant: ErpButtonVariant.secondary,
                onPressed: _load,
              ),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: strings.t(
                'Filter by action, entity, or tenant...',
                'تصفية حسب الإجراء أو المتجر...',
              ),
              suffixIcon: VoiceMicButton(onTextRecognized: (v) => setState(() => _search = v.trim())),
            ),
            onChanged: (v) => setState(() => _search = v.trim()),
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
                icon: Icons.history_rounded,
                title: strings.t('No audit logs found', 'لا توجد سجلات'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: filtered,
                columns: [
                  ErpColumn(
                    label: strings.t('Time', 'الوقت'),
                    cellBuilder: (r) => Text(fmtDateTime(r['created_at'])),
                  ),
                  ErpColumn(
                    label: strings.t('Actor', 'المنفذ'),
                    cellBuilder: (r) =>
                        Text((r['actor_auth_user_id'] ?? '—').toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Action', 'الإجراء'),
                    cellBuilder: (r) => ErpBadge(
                        label: (r['action'] ?? '').toString(),
                        tone: ErpBadgeTone.primary),
                  ),
                  ErpColumn(
                    label: strings.t('Entity', 'الكيان'),
                    cellBuilder: (r) =>
                        Text((r['entity_type'] ?? '').toString()),
                  ),
                  ErpColumn(
                    label: strings.t('Customer', 'العميل'),
                    cellBuilder: (r) => Text(
                        (r['saas_tenants']?['store_name'] ?? '—').toString()),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
