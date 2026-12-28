import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/sync/sync_engine.dart';
import '../data/ai_model_manager.dart';
import '../data/local_ai_agent_service.dart';
import 'ai_model_manager_sheet.dart';

class AiAgentScreen extends ConsumerStatefulWidget {
  const AiAgentScreen({super.key});

  @override
  ConsumerState<AiAgentScreen> createState() => _AiAgentScreenState();
}

class _AiAgentScreenState extends ConsumerState<AiAgentScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<AiAgentMessage> _messages = [];
  bool _autoExecute = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(aiModelManagerProvider.notifier).initializeOnDemand(),
    );
    _messages.add(
      AiAgentMessage(
        id: 'welcome',
        isUser: false,
        text: 'مرحباً بك في **الوكيل الذكي المحلي**!\n'
            'أعمل مباشرة على قاعدة البيانات المحلية بدون إنترنت ولدي صلاحية تحليل البيانات، حساب إجمالي العملاء والديون، وإضافة العملاء وتنفيذ كافة العمليات.',
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendPrompt([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _busy) return;
    if (preset == null) _inputCtrl.clear();

    setState(() {
      _messages.add(
        AiAgentMessage(
          id: 'u-${DateTime.now().microsecondsSinceEpoch}',
          isUser: true,
          text: text,
          timestamp: DateTime.now(),
        ),
      );
      _busy = true;
    });
    _scrollToBottom();

    final reply = await ref
        .read(localAiAgentServiceProvider)
        .processQuery(text, autoExecute: _autoExecute, history: _messages);

    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _busy = false;
    });
    _scrollToBottom();
  }

  Future<void> _confirmPending(AiPendingAction action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final reply = await ref.read(localAiAgentServiceProvider).confirmAction(action);
    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _busy = false;
    });
    _scrollToBottom();
  }

  Future<void> _openModelManagerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ErpColors.surface(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => const AiModelManagerSheet(),
    );
  }

  Future<void> _openLlmSettingsDialog() async {
    final svc = ref.read(localAiAgentServiceProvider);
    final cfg = svc.loadLlmSettings();
    String provider = cfg['provider'] ?? 'gemini';
    final keyCtrl = TextEditingController(text: cfg['apiKey'] ?? '');

    await showErpDialog<void>(
      context: context,
      title: 'إعدادات نموذج الذكاء الاصطناعي (Online)',
      subtitle: 'لتشغيل الإجابة على جميع أسئلة العالم مع فهم كامل لنظام تمويناتك (أوفلاين يعمل بدون مفتاح)',
      maxWidth: 460,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ErpDropdown<String>(
              label: 'المزود (Provider)',
              value: provider,
              items: const [
                DropdownMenuItem(value: 'gemini', child: Text('Google Gemini 2.5 Flash (مجاني)')),
                DropdownMenuItem(value: 'openai', child: Text('OpenAI GPT-4o-mini')),
              ],
              onChanged: (v) {
                if (v != null) setModalState(() => provider = v);
              },
            ),
            const SizedBox(height: ErpSpacing.sm),
            ErpTextField(
              label: 'مفتاح API Key',
              controller: keyCtrl,
              obscureText: true,
              hintText: provider == 'gemini' ? 'AIza...' : 'sk-...',
            ),
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ErpButton(
                  label: 'إلغاء',
                  variant: ErpButtonVariant.secondary,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
                const SizedBox(width: ErpSpacing.xs),
                ErpButton(
                  label: 'حفظ',
                  onPressed: () {
                    svc.saveLlmSettings(provider: provider, apiKey: keyCtrl.text);
                    Navigator.of(ctx).pop();
                    ErpToast.show(
                      context,
                      'تم حفظ إعدادات النموذج بنجاح',
                      tone: ErpBadgeTone.success,
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAllActionsSheet() async {
    final categories = <Map<String, dynamic>>[
      {
        'title': 'العملاء والديون',
        'items': [
          {'label': 'حساب إجمالي العملاء والديون', 'cmd': 'احسب إجمالي العملاء', 'run': true},
          {'label': 'إضافة عميل جديد (نموذج)', 'cmd': '', 'run': false, 'dialog': true},
          {'label': 'تسجيل دفعة لعميل', 'cmd': 'سجل دفعة 5000 للعميل ', 'run': false},
          {'label': 'تسجيل دين على عميل', 'cmd': 'سجل دين 2000 على العميل ', 'run': false},
          {'label': 'تصفية حساب عميل', 'cmd': 'صفّي حساب ', 'run': false},
          {'label': 'تجميد / فك تجميد عميل', 'cmd': 'تجميد العميل ', 'run': false},
        ],
      },
      {
        'title': 'المنتجات والمخزون',
        'items': [
          {'label': 'تحليل المخزون والنواقص', 'cmd': 'تحليل المخزون', 'run': true},
          {'label': 'إضافة منتج جديد', 'cmd': 'أضف منتج سكر بسعر 2500 تكلفة 2100 كمية 20', 'run': false},
          {'label': 'تعديل سعر منتج', 'cmd': 'عدل سعر سكر إلى 2800', 'run': false},
          {'label': 'إضافة تصنيف جديد', 'cmd': 'أضف تصنيف مشروبات', 'run': false},
          {'label': 'تحويل مخزون / جرد', 'cmd': 'أنشئ جرد مخزون', 'run': true},
        ],
      },
      {
        'title': 'المبيعات والمشتريات والموردون',
        'items': [
          {'label': 'تحليل المبيعات والفواتير', 'cmd': 'تحليل المبيعات', 'run': true},
          {'label': 'إصدار فاتورة بيع سريعة', 'cmd': 'بع 2 سكر', 'run': false},
          {'label': 'إلغاء آخر فاتورة', 'cmd': 'ألغ فاتورة', 'run': true},
          {'label': 'إضافة مورد جديد', 'cmd': 'أضف مورد شركة الأغذية هاتف 777999888', 'run': false},
          {'label': 'تسجيل فاتورة شراء', 'cmd': 'فاتورة شراء سكر كمية 10 بسعر 20000', 'run': false},
        ],
      },
      {
        'title': 'المحاسبة والفروع والمستخدمون',
        'items': [
          {'label': 'تحليل الأرباح والمصروفات', 'cmd': 'صافي الربح', 'run': true},
          {'label': 'تسجيل مصروف', 'cmd': 'سجل مصروف 3000 كهرباء', 'run': false},
          {'label': 'إضافة فرع أو مستودع', 'cmd': 'أضف فرع الفرع الثاني', 'run': false},
          {'label': 'إضافة مستخدم محلي', 'cmd': 'أضف مستخدم ahmed كلمة مرور 12345678', 'run': false},
          {'label': 'عرض سجل التدقيق', 'cmd': 'سجل التدقيق', 'run': true},
        ],
      },
      {
        'title': 'الإعدادات والنسخ الاحتياطي والمزامنة',
        'items': [
          {'label': 'تغيير اسم المتجر', 'cmd': 'غيّر اسم المتجر إلى بقالة النور', 'run': false},
          {'label': 'إنشاء نسخة احتياطية', 'cmd': 'نسخة احتياطية', 'run': true},
          {'label': 'فحص تنبيهات المخزون', 'cmd': 'افحص التنبيهات', 'run': true},
          {'label': 'مزامنة البيانات الآن', 'cmd': 'زامن الآن', 'run': true},
        ],
      },
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ErpColors.surface(context),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (ctx, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.all(ErpSpacing.md),
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: ErpColors.primaryOf(context)),
                const SizedBox(width: 8),
                Text('جميع عمليات الوكيل الذكي', style: ErpTypography.h2(ctx)),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
            for (final cat in categories) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(cat['title'] as String, style: ErpTypography.h3(ctx)),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in (cat['items'] as List<Map<String, dynamic>>))
                    ActionChip(
                      label: Text(item['label'] as String, style: ErpTypography.caption(ctx)),
                      backgroundColor: ErpColors.surface(ctx),
                      side: BorderSide(color: ErpColors.border(ctx)),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        if (item['dialog'] == true) {
                          _openQuickAddCustomerDialog();
                        } else if (item['run'] == true) {
                          _sendPrompt(item['cmd'] as String);
                        } else {
                          _inputCtrl.text = item['cmd'] as String;
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openQuickAddCustomerDialog() async {
    final strings = ErpStrings.of(context);
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final limitCtrl = TextEditingController();
    await showErpDialog<void>(
      context: context,
      title: strings.t('AI Quick Add Customer', 'إضافة عميل عبر الوكيل الذكي'),
      maxWidth: 420,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpTextField(
            label: strings.t('Customer Name *', 'اسم العميل *'),
            controller: nameCtrl,
            hintText: 'محمد علي',
          ),
          const SizedBox(height: ErpSpacing.sm),
          ErpTextField(
            label: strings.t('Phone', 'رقم الهاتف'),
            controller: phoneCtrl,
            hintText: '777123456',
          ),
          const SizedBox(height: ErpSpacing.sm),
          ErpTextField(
            label: strings.t('Credit Limit', 'حد الائتمان'),
            controller: limitCtrl,
            hintText: '50000',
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
                label: strings.t('Execute', 'تنفيذ الإضافة'),
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final phone = phoneCtrl.text.trim();
                  final lim = limitCtrl.text.trim();
                  Navigator.of(ctx).pop();
                  final cmd = 'أضف عميل $name'
                      '${phone.isNotEmpty ? ' هاتف $phone' : ''}'
                      '${lim.isNotEmpty ? ' حد $lim' : ''}';
                  _sendPrompt(cmd);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  ErpBadgeTone _tone(String? t) {
    switch (t) {
      case 'success':
        return ErpBadgeTone.success;
      case 'warning':
        return ErpBadgeTone.warning;
      case 'danger':
        return ErpBadgeTone.danger;
      case 'info':
        return ErpBadgeTone.info;
      default:
        return ErpBadgeTone.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final sync = ref.watch(syncStatusProvider);
    final modelState = ref.watch(aiModelManagerProvider);
    final isOffline = sync.connectionState == SyncConnectionState.offline;
    return Padding(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ErpSectionHeader(
            title: strings.t('Smart AI Agent', 'الوكيل الذكي الشامل'),
            subtitle: strings.t(
              'Works online & offline: smart analytics, memory, multi-commands & all ERP actions',
              'يعمل أونلاين وأوفلاين: تحليل ذكي، ذاكرة سياقية، أوامر مركبة، وجميع عمليات النظام',
            ),
            trailing: Wrap(
              spacing: ErpSpacing.xs,
              runSpacing: ErpSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  onTap: _openModelManagerSheet,
                  child: ErpBadge(
                    label: modelState.status == AiModelStatus.ready
                        ? 'GGUF جاهز'
                        : modelState.status == AiModelStatus.downloading
                            ? 'تنزيل ${(modelState.progress * 100).toStringAsFixed(0)}%'
                            : 'النموذج المحلي: غير محمّل',
                    tone: modelState.status == AiModelStatus.ready
                        ? ErpBadgeTone.success
                        : ErpBadgeTone.info,
                  ),
                ),
                ErpBadge(
                  label: isOffline
                      ? 'أوفلاين (${sync.pendingCount} بالانتظار)'
                      : 'أونلاين • متزامن',
                  tone: isOffline ? ErpBadgeTone.warning : ErpBadgeTone.success,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      strings.t('Auto-Execute', 'تنفيذ مباشر'),
                      style: ErpTypography.caption(context),
                    ),
                    Switch(
                      value: _autoExecute,
                      onChanged: (v) => setState(() => _autoExecute = v),
                    ),
                  ],
                ),
                ErpButton(
                  label: strings.t('Offline Model', 'النموذج المحلي'),
                  icon: Icons.memory_rounded,
                  variant: ErpButtonVariant.secondary,
                  onPressed: _openModelManagerSheet,
                ),
                ErpButton(
                  label: strings.t('Model Settings', 'إعدادات السحابة'),
                  icon: Icons.tune_rounded,
                  variant: ErpButtonVariant.secondary,
                  onPressed: _openLlmSettingsDialog,
                ),
                ErpButton(
                  label: strings.t('All Actions', 'جميع العمليات'),
                  icon: Icons.apps_rounded,
                  variant: ErpButtonVariant.secondary,
                  onPressed: _openAllActionsSheet,
                ),
                ErpButton(
                  label: strings.t('Clear', 'مسح'),
                  icon: Icons.delete_sweep_outlined,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () {
                    setState(() {
                      _messages.removeRange(1, _messages.length);
                    });
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _QuickChip(
                  icon: Icons.wb_sunny_outlined,
                  label: 'ملخص اليوم الذكي',
                  onTap: () => _sendPrompt('ملخص اليوم'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.analytics_outlined,
                  label: 'تحليل شامل للبيانات',
                  onTap: () => _sendPrompt('حلل البيانات'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.people_alt_outlined,
                  label: 'حساب إجمالي العملاء والديون',
                  onTap: () => _sendPrompt('احسب إجمالي العملاء'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.person_add_alt_1_outlined,
                  label: 'إضافة عميل جديد',
                  onTap: _openQuickAddCustomerDialog,
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.point_of_sale_outlined,
                  label: 'تحليل المبيعات',
                  onTap: () => _sendPrompt('تحليل المبيعات'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.inventory_2_outlined,
                  label: 'تحليل المخزون والنواقص',
                  onTap: () => _sendPrompt('تحليل المخزون'),
                ),
                const SizedBox(width: ErpSpacing.xs),
                _QuickChip(
                  icon: Icons.backup_outlined,
                  label: 'نسخة احتياطية',
                  onTap: () => _sendPrompt('أنشئ نسخة احتياطية'),
                ),
              ],
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: ErpColors.surface(context),
                borderRadius: BorderRadius.circular(ErpRadius.lg),
                border: Border.all(color: ErpColors.border(context)),
              ),
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(ErpSpacing.md),
                itemCount: _messages.length + (_busy ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_busy && index == _messages.length) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('جاري التحليل والتنفيذ محلياً...'),
                        ],
                      ),
                    );
                  }
                  final msg = _messages[index];
                  return _MessageBubble(
                    msg: msg,
                    toneResolver: _tone,
                    onConfirmAction: _confirmPending,
                    onNavigate: (route) => context.go(route),
                    onSuggestionTap: (s) => _sendPrompt(s),
                    onOpenSettings: _openLlmSettingsDialog,
                    onOpenModelManager: _openModelManagerSheet,
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: ErpSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ErpTextField(
                  controller: _inputCtrl,
                  hintText: 'اكتب أو تحدث: احسب إجمالي العملاء / أضف عميل ... / حلل البيانات',
                  onSubmitted: (_) => _sendPrompt(),
                ),
              ),
              const SizedBox(width: ErpSpacing.xs),
              if (_busy)
                ErpButton(
                  label: strings.t('Stop', 'إيقاف'),
                  icon: Icons.stop_rounded,
                  variant: ErpButtonVariant.danger,
                  onPressed: () {
                    ref.read(localAiAgentServiceProvider).cancelActiveInference();
                    setState(() => _busy = false);
                  },
                )
              else
                ErpButton(
                  label: strings.t('Send', 'إرسال'),
                  icon: Icons.send_rounded,
                  onPressed: () => _sendPrompt(),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: ErpColors.primaryOf(context)),
      label: Text(label, style: ErpTypography.caption(context)),
      backgroundColor: ErpColors.surface(context),
      side: BorderSide(color: ErpColors.border(context)),
      onPressed: onTap,
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final AiAgentMessage msg;
  final ErpBadgeTone Function(String?) toneResolver;
  final void Function(AiPendingAction) onConfirmAction;
  final void Function(String route) onNavigate;
  final void Function(String suggestion) onSuggestionTap;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenModelManager;

  const _MessageBubble({
    required this.msg,
    required this.toneResolver,
    required this.onConfirmAction,
    required this.onNavigate,
    required this.onSuggestionTap,
    required this.onOpenSettings,
    required this.onOpenModelManager,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = msg.isUser;
    final align = isUser ? Alignment.centerRight : Alignment.centerLeft;
    final bg = isUser
        ? ErpColors.primaryOf(context).withValues(alpha: 0.16)
        : ErpColors.surface(context);
    final border = isUser
        ? ErpColors.primaryOf(context).withValues(alpha: 0.4)
        : msg.isSuccess
            ? Colors.teal.withValues(alpha: 0.5)
            : ErpColors.border(context);

    return Align(
      alignment: align,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 680),
        margin: const EdgeInsets.only(bottom: ErpSpacing.sm),
        padding: const EdgeInsets.all(ErpSpacing.md),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(ErpRadius.md),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isUser ? Icons.person_outline : Icons.auto_awesome,
                  size: 16,
                  color: isUser ? ErpColors.primaryOf(context) : Colors.tealAccent,
                ),
                const SizedBox(width: 6),
                Text(
                  isUser ? 'أنت' : 'الوكيل الذكي المحلي',
                  style: ErpTypography.micro(context).copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SelectableText(
              msg.text.replaceAll('**', ''),
              style: ErpTypography.body(context),
            ),
            if (msg.metrics.isNotEmpty) ...[
              const SizedBox(height: ErpSpacing.sm),
              Wrap(
                spacing: ErpSpacing.xs,
                runSpacing: ErpSpacing.xs,
                children: msg.metrics.map((m) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: ErpColors.surface(context),
                      borderRadius: BorderRadius.circular(ErpRadius.sm),
                      border: Border.all(color: ErpColors.border(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(m.label, style: ErpTypography.micro(context)),
                        const SizedBox(height: 2),
                        ErpBadge(label: m.value, tone: toneResolver(m.tone)),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
            if (msg.rows.isNotEmpty) ...[
              const SizedBox(height: ErpSpacing.sm),
              ...msg.rows.map((r) => Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: ErpColors.surface(context),
                      borderRadius: BorderRadius.circular(ErpRadius.sm),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r['title'] ?? '', style: ErpTypography.caption(context)),
                              if ((r['subtitle'] ?? '').isNotEmpty)
                                Text(r['subtitle']!, style: ErpTypography.micro(context)),
                            ],
                          ),
                        ),
                        Text(
                          r['trailing'] ?? '',
                          style: ErpTypography.tabular(context, weight: FontWeight.w700),
                        ),
                      ],
                    ),
                  )),
            ],
            if (msg.pendingAction != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: ErpColors.surface(context),
                  borderRadius: BorderRadius.circular(ErpRadius.sm),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(msg.pendingAction!.title, style: ErpTypography.h3(context)),
                          Text(msg.pendingAction!.summary, style: ErpTypography.caption(context)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ErpButton(
                      label: 'تأكيد وتنفيذ',
                      icon: Icons.check_circle_outline,
                      onPressed: () => onConfirmAction(msg.pendingAction!),
                    ),
                  ],
                ),
              ),
            ],
            if (msg.suggestions.isNotEmpty) ...[
              const SizedBox(height: ErpSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.suggestions
                    .map(
                      (s) => ActionChip(
                        label: Text(s, style: ErpTypography.micro(context)),
                        backgroundColor: ErpColors.surface(context),
                        side: BorderSide(
                          color: ErpColors.primaryOf(context).withValues(alpha: 0.4),
                        ),
                        onPressed: () => onSuggestionTap(s),
                      ),
                    )
                    .toList(),
              ),
            ],
            if (msg.suggestModelDownload) ...[
              const SizedBox(height: ErpSpacing.sm),
              ErpButton(
                label: 'تنزيل وتشغيل النموذج المحلي (GGUF)',
                icon: Icons.memory_rounded,
                variant: ErpButtonVariant.secondary,
                onPressed: onOpenModelManager,
              ),
            ],
            if (msg.needsApiKey) ...[
              const SizedBox(height: ErpSpacing.sm),
              ErpButton(
                label: 'إضافة مفتاح الذكاء الاصطناعي ⚙️',
                icon: Icons.key_outlined,
                onPressed: onOpenSettings,
              ),
            ],
            if (msg.navigateRoute != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              ErpButton(
                label: msg.navigateLabel ?? 'فتح الصفحة',
                icon: Icons.open_in_new_outlined,
                variant: ErpButtonVariant.secondary,
                onPressed: () => onNavigate(msg.navigateRoute!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
