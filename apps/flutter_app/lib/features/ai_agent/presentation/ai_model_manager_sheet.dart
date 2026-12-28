import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../data/ai_model_manager.dart';

class AiModelManagerSheet extends ConsumerStatefulWidget {
  const AiModelManagerSheet({super.key});

  @override
  ConsumerState<AiModelManagerSheet> createState() =>
      _AiModelManagerSheetState();
}

class _AiModelManagerSheetState extends ConsumerState<AiModelManagerSheet> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(aiModelManagerProvider.notifier).initializeOnDemand(),
    );
  }

  String _statusLabel(AiModelStatus status) {
    return switch (status) {
      AiModelStatus.notDownloaded => 'غير منزّل',
      AiModelStatus.downloadAvailable => 'متاح للتنزيل عند الطلب',
      AiModelStatus.downloading => 'جاري التنزيل...',
      AiModelStatus.paused => 'متوقف مؤقتاً',
      AiModelStatus.downloadFailed => 'فشل التنزيل',
      AiModelStatus.downloadCompleted => 'تم التنزيل (جاهز للتحميل في الذاكرة)',
      AiModelStatus.loading => 'جاري تحميل النموذج في الذاكرة...',
      AiModelStatus.ready => 'جاهز ويعمل أوفلاين 100%',
      AiModelStatus.insufficientMemory => 'الذاكرة (RAM) غير كافية',
      AiModelStatus.modelCorrupted => 'ملف النموذج تالف',
    };
  }

  ErpBadgeTone _statusTone(AiModelStatus status) {
    return switch (status) {
      AiModelStatus.ready => ErpBadgeTone.success,
      AiModelStatus.downloadCompleted => ErpBadgeTone.info,
      AiModelStatus.downloading || AiModelStatus.loading => ErpBadgeTone.primary,
      AiModelStatus.paused || AiModelStatus.insufficientMemory => ErpBadgeTone.warning,
      AiModelStatus.downloadFailed || AiModelStatus.modelCorrupted => ErpBadgeTone.danger,
      _ => ErpBadgeTone.neutral,
    };
  }

  String _fmtMb(int bytes) => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(aiModelManagerProvider);
    final mgr = ref.read(aiModelManagerProvider.notifier);
    final model = st.selectedModel;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (ctx, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.all(ErpSpacing.md),
        children: [
          Row(
            children: [
              Icon(Icons.memory_rounded, color: ErpColors.primaryOf(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'إدارة النموذج الذكي المحلي (GGUF)',
                  style: ErpTypography.h2(ctx),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            'يُنزّل النموذج عند الطلب فقط خارج ملف التطبيق APK ويعمل بعدها دون إنترنت.',
            style: ErpTypography.caption(ctx),
          ),
          const SizedBox(height: ErpSpacing.sm),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('تعطيل النموذج المحلي بالكامل', style: ErpTypography.body(ctx)),
            subtitle: Text(
              'يبقى التطبيق بالكامل وأوامر المتجر تعمل بدون النموذج',
              style: ErpTypography.micro(ctx),
            ),
            value: st.aiDisabled,
            onChanged: (v) => mgr.setAiDisabled(v),
          ),
          const Divider(),
          if (st.memoryInfo != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ErpBadge(
                  label: 'إجمالي RAM: ${st.memoryInfo!.totalRamMb} MB',
                  tone: ErpBadgeTone.neutral,
                ),
                ErpBadge(
                  label: 'المتاح حالياً: ${st.memoryInfo!.availableRamMb} MB',
                  tone: st.memoryInfo!.availableRamMb >= model.requiredAvailableRamMb
                      ? ErpBadgeTone.success
                      : ErpBadgeTone.warning,
                ),
                if (st.lastLoadMs != null)
                  ErpBadge(
                    label: 'زمن التحميل: ${st.lastLoadMs} ms',
                    tone: ErpBadgeTone.info,
                  ),
                if (st.lastTokensPerSec != null)
                  ErpBadge(
                    label: 'السرعة: ${st.lastTokensPerSec!.toStringAsFixed(1)} tok/s',
                    tone: ErpBadgeTone.primary,
                  ),
              ],
            ),
            const SizedBox(height: ErpSpacing.sm),
          ],
          Text('اختر النموذج:', style: ErpTypography.h3(ctx)),
          const SizedBox(height: 6),
          for (final m in kSupportedLocalAiModels)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: ErpColors.surface(ctx),
                borderRadius: BorderRadius.circular(ErpRadius.md),
                border: Border.all(
                  color: m.id == st.selectedModelId
                      ? ErpColors.primaryOf(context)
                      : ErpColors.border(ctx),
                ),
              ),
              child: ListTile(
                onTap: st.status == AiModelStatus.downloading
                    ? null
                    : () => mgr.selectModel(m.id),
                leading: Icon(
                  m.id == st.selectedModelId
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: m.id == st.selectedModelId
                      ? ErpColors.primaryOf(context)
                      : null,
                ),
                title: Row(
                  children: [
                    Expanded(child: Text(m.nameAr, style: ErpTypography.h3(ctx))),
                    ErpBadge(
                      label: '${m.sizeMb.toStringAsFixed(0)} MB',
                      tone: ErpBadgeTone.info,
                    ),
                  ],
                ),
                subtitle: Text(
                  '${m.descriptionAr}\nالعربية: ${m.arabicQuality} • يتطلب RAM متاح ${m.requiredAvailableRamMb} MB',
                  style: ErpTypography.micro(ctx),
                ),
              ),
            ),
          const SizedBox(height: ErpSpacing.sm),
          Container(
            padding: const EdgeInsets.all(ErpSpacing.md),
            decoration: BoxDecoration(
              color: ErpColors.surface(ctx),
              borderRadius: BorderRadius.circular(ErpRadius.md),
              border: Border.all(color: ErpColors.border(ctx)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('الحالة:', style: ErpTypography.caption(ctx)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ErpBadge(
                        label: _statusLabel(st.status),
                        tone: _statusTone(st.status),
                      ),
                    ),
                  ],
                ),
                if (st.status == AiModelStatus.downloading ||
                    st.status == AiModelStatus.paused) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: st.progress),
                  const SizedBox(height: 4),
                  Text(
                    '${_fmtMb(st.downloadedBytes)} / ${_fmtMb(st.totalBytes)} (${(st.progress * 100).toStringAsFixed(1)}%)',
                    style: ErpTypography.micro(ctx),
                  ),
                ],
                if (st.errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    st.errorMessage!,
                    style: ErpTypography.caption(ctx).copyWith(color: Colors.redAccent),
                  ),
                ],
                const SizedBox(height: ErpSpacing.md),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!st.aiDisabled &&
                        (st.status == AiModelStatus.notDownloaded ||
                            st.status == AiModelStatus.downloadAvailable ||
                            st.status == AiModelStatus.downloadFailed))
                      ErpButton(
                        label: st.status == AiModelStatus.downloadFailed
                            ? 'إعادة المحاولة'
                            : 'تنزيل النموذج (${model.sizeMb.toStringAsFixed(0)} MB)',
                        icon: Icons.download_rounded,
                        onPressed: () => mgr.startOrResumeDownload(),
                      ),
                    if (st.status == AiModelStatus.downloading) ...[
                      ErpButton(
                        label: 'إيقاف مؤقت',
                        icon: Icons.pause_rounded,
                        variant: ErpButtonVariant.secondary,
                        onPressed: () => mgr.pauseDownload(),
                      ),
                      ErpButton(
                        label: 'إلغاء',
                        icon: Icons.close_rounded,
                        variant: ErpButtonVariant.danger,
                        onPressed: () => mgr.cancelDownload(),
                      ),
                    ],
                    if (st.status == AiModelStatus.paused) ...[
                      ErpButton(
                        label: 'استئناف التنزيل',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => mgr.startOrResumeDownload(),
                      ),
                      ErpButton(
                        label: 'إلغاء',
                        icon: Icons.close_rounded,
                        variant: ErpButtonVariant.danger,
                        onPressed: () => mgr.cancelDownload(),
                      ),
                    ],
                    if (!st.aiDisabled &&
                        (st.status == AiModelStatus.downloadCompleted ||
                            st.status == AiModelStatus.insufficientMemory))
                      ErpButton(
                        label: 'تشغيل النموذج في الذاكرة',
                        icon: Icons.bolt_rounded,
                        onPressed: () => mgr.loadDownloadedModel(),
                      ),
                    if (st.status == AiModelStatus.ready)
                      ErpButton(
                        label: 'تفريغ من الذاكرة',
                        icon: Icons.eject_rounded,
                        variant: ErpButtonVariant.secondary,
                        onPressed: () => mgr.unloadModel(),
                      ),
                    if (st.status == AiModelStatus.downloadCompleted ||
                        st.status == AiModelStatus.ready ||
                        st.status == AiModelStatus.modelCorrupted ||
                        st.status == AiModelStatus.insufficientMemory)
                      ErpButton(
                        label: 'حذف النموذج',
                        icon: Icons.delete_outline,
                        variant: ErpButtonVariant.danger,
                        onPressed: () => mgr.deleteModel(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
