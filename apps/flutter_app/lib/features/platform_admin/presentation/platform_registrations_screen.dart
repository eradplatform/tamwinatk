import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformRegistrationsScreen extends ConsumerStatefulWidget {
  const PlatformRegistrationsScreen({super.key});

  @override
  ConsumerState<PlatformRegistrationsScreen> createState() => _PlatformRegistrationsScreenState();
}

class _PlatformRegistrationsScreenState extends ConsumerState<PlatformRegistrationsScreen> {
  String _status = 'PENDING_APPROVAL';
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
        'list_registrations',
        {'status': _status},
        forceRefresh,
      ) as Map<String, dynamic>;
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

  Future<void> _approve(Map<String, dynamic> reg, ErpStrings strings) async {
    String planCode = (reg['requested_plan_code'] ?? 'STARTER').toString();
    String period = 'MONTHLY';
    final priceCtrl = TextEditingController();
    final daysCtrl = TextEditingController(text: '30');

    final ok = await showErpDialog<bool>(
      context: context,
      title: strings.t('Approve Registration & Issue Token', 'الموافقة وإصدار رمز التفعيل'),
      subtitle: '${reg['store_name']} (${reg['phone'] ?? reg['email']})',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: planCode,
              decoration: InputDecoration(labelText: strings.t('Subscription Plan', 'الباقة')),
              items: const [
                DropdownMenuItem(value: 'STARTER', child: Text('STARTER')),
                DropdownMenuItem(value: 'PRO', child: Text('PRO')),
                DropdownMenuItem(value: 'ENTERPRISE', child: Text('ENTERPRISE')),
              ],
              onChanged: (v) {
                if (v != null) setModal(() => planCode = v);
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: period,
              decoration: InputDecoration(labelText: strings.t('Plan Duration / Token Validity', 'مدة الباقة وصلاحية العمل دون إنترنت')),
              items: [
                DropdownMenuItem(value: 'WEEKLY', child: Text(strings.t('Weekly (7 days)', 'أسبوعي (7 أيام)'))),
                DropdownMenuItem(value: 'MONTHLY', child: Text(strings.t('Monthly (30 days)', 'شهري (30 يوم)'))),
                DropdownMenuItem(value: 'YEARLY', child: Text(strings.t('Yearly (365 days)', 'سنوي (365 يوم)'))),
                DropdownMenuItem(value: 'CUSTOM', child: Text(strings.t('Custom Days', 'مدة مخصصة بالأيام'))),
              ],
              onChanged: (v) {
                if (v != null) {
                  setModal(() {
                    period = v;
                    if (v == 'WEEKLY') daysCtrl.text = '7';
                    if (v == 'MONTHLY') daysCtrl.text = '30';
                    if (v == 'YEARLY') daysCtrl.text = '365';
                  });
                }
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: ErpTextField(label: strings.t('Custom Price (Optional)', 'سعر مخصص (اختياري)'), controller: priceCtrl, keyboardType: TextInputType.number)),
                const SizedBox(width: 8),
                Expanded(
                  child: ErpTextField(
                    label: strings.t('Offline Days', 'أيام العمل أوفلاين'),
                    controller: daysCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setModal(() => period = 'CUSTOM'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(label: strings.t('Cancel', 'إلغاء'), variant: ErpButtonVariant.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
                const SizedBox(width: 8),
                ErpButton(label: strings.t('Approve & Generate Token', 'اعتماد وتوليد الرمز'), onPressed: () => Navigator.of(ctx).pop(true)),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final durationDays = int.tryParse(daysCtrl.text.trim()) ?? 30;
    final res = await callSaasAdmin(ref, 'approve_registration', {
      'registrationId': reg['id'],
      'planCode': planCode,
      if (priceCtrl.text.trim().isNotEmpty) 'agreedPrice': double.tryParse(priceCtrl.text.trim()),
      'durationDays': durationDays,
    }) as Map<String, dynamic>;

    ref.invalidate(platformDashboardProvider);
    await _load();

    final code = res['activationCode']?.toString();
    final expiresAt = res['subscription']?['expires_at']?.toString();
    if (code != null && mounted) {
      await showErpDialog<void>(
        context: context,
        title: strings.t('Activation Token Generated', 'تم توليد رمز التفعيل والترخيص'),
        subtitle: strings.t(
          'Send this token to the customer. Their offline license will remain active for $durationDays days (until ${fmtDate(expiresAt)}).',
          'أرسل هذا الرمز للعميل. سيعمل التطبيق لديه دون إنترنت لمدة $durationDays يوماً (حتى ${fmtDate(expiresAt)}) ثم سيطلب رمزاً جديداً.',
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
  }

  Future<void> _reject(Map<String, dynamic> reg, ErpStrings strings) async {
    final reasonCtrl = TextEditingController();
    final ok = await showErpDialog<bool>(
      context: context,
      title: strings.t('Reject Registration', 'رفض طلب التسجيل'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpTextField(label: strings.t('Rejection Reason', 'سبب الرفض'), controller: reasonCtrl),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ErpButton(label: strings.t('Cancel', 'إلغاء'), variant: ErpButtonVariant.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
              const SizedBox(width: 8),
              ErpButton(label: strings.t('Reject', 'رفض'), variant: ErpButtonVariant.danger, onPressed: () => Navigator.of(ctx).pop(true)),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;
    await callSaasAdmin(ref, 'reject_registration', {'registrationId': reg['id'], 'reason': reasonCtrl.text.trim()});
    ref.invalidate(platformDashboardProvider);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final filtered = _items.where((r) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return (r['store_name'] ?? '').toString().toLowerCase().contains(q) ||
          (r['email'] ?? '').toString().toLowerCase().contains(q) ||
          (r['phone'] ?? '').toString().toLowerCase().contains(q) ||
          (r['full_name'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.all(ErpSpacing.lg),
        children: [
          PlatformPageHeader(
            title: strings.t('Registration Approvals', 'طلبات التسجيل والموافقات'),
            subtitle: strings.t('Review Google/Email customer signups before granting access', 'مراجعة طلبات تسجيل العملاء الجدد والموافقة عليها أو رفضها'),
            actions: [
              ErpButton(label: strings.t('Refresh', 'تحديث'), icon: Icons.refresh_rounded, variant: ErpButtonVariant.secondary, onPressed: () => _load(forceRefresh: true)),
            ],
          ),
          const SizedBox(height: ErpSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (code, label) in [
                ('PENDING_APPROVAL', strings.t('Pending', 'قيد الانتظار')),
                ('APPROVED', strings.t('Approved', 'معتمد')),
                ('REJECTED', strings.t('Rejected', 'مرفوض')),
                ('ALL', strings.t('All', 'الكل')),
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
                    hintText: strings.t('Search store or email...', 'بحث بالمتجر أو البريد...'),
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
            ErpErrorState(title: strings.t('Error loading registrations', 'خطأ في تحميل الطلبات'), message: _error!, onRetry: () => _load(forceRefresh: true))
          else if (filtered.isEmpty)
            ErpEmptyState(icon: Icons.how_to_reg_outlined, title: strings.t('No registrations found', 'لا توجد طلبات مطابقة'))
          else
            ErpCard(
              child: ErpDataTable<Map<String, dynamic>>(
                rows: filtered,
                columns: [
                  ErpColumn(label: strings.t('Store / Business', 'المتجر / النشاط'), cellBuilder: (r) => Text((r['store_name'] ?? '—').toString())),
                  ErpColumn(label: strings.t('Owner / Email', 'المالك / البريد'), cellBuilder: (r) => Text('${r['full_name'] ?? ''} • ${r['email'] ?? ''}')),
                  ErpColumn(label: strings.t('Phone', 'رقم الهاتف'), cellBuilder: (r) => Text((r['phone'] ?? '—').toString())),
                  ErpColumn(label: strings.t('Plan', 'الباقة'), cellBuilder: (r) => Text((r['requested_plan_code'] ?? 'STARTER').toString())),
                  ErpColumn(
                    label: strings.t('Status', 'الحالة'),
                    cellBuilder: (r) {
                      final s = (r['status'] ?? 'PENDING_APPROVAL').toString();
                      final tone = s == 'APPROVED' ? ErpBadgeTone.success : (s == 'REJECTED' ? ErpBadgeTone.danger : ErpBadgeTone.warning);
                      return ErpBadge(label: s, tone: tone);
                    },
                  ),
                  ErpColumn(label: strings.t('Date', 'التاريخ'), cellBuilder: (r) => Text(fmtDate(r['created_at']))),
                  ErpColumn(
                    label: strings.t('Actions', 'إجراءات'),
                    cellBuilder: (r) {
                      final s = (r['status'] ?? 'PENDING_APPROVAL').toString();
                      return Wrap(
                        spacing: 6,
                        children: [
                          if (s == 'PENDING_APPROVAL')
                            ErpButton(label: strings.t('Approve', 'موافقة'), onPressed: () => _approve(r, strings)),
                          if (s == 'PENDING_APPROVAL')
                            ErpButton(label: strings.t('Reject', 'رفض'), variant: ErpButtonVariant.danger, onPressed: () => _reject(r, strings)),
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
