import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/providers/workspace_provider.dart';
import '../../../features/auth/presentation/auth_provider.dart';

/// Displays ERAD-governed subscription status, expiry & grace period, enabled/disabled
/// feature entitlements, and a direct manual renewal link to ERAD.
/// Local plan-switching is disabled: ERAD Platform Admin is the sole billing authority.
class SubscriptionScreen extends ConsumerWidget {
  const SubscriptionScreen({super.key});

  Future<void> _openEradRenewal(BuildContext context, ErpStrings strings) async {
    ErpToast.show(
      context,
      strings.t(
        'Independent Grocery System — contact your system administrator for plan updates.',
        'نظام تمويناتك المستقل — تواصل مع مدير النظام لتحديث الخطة.',
      ),
      tone: ErpBadgeTone.info,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenantAsync = ref.watch(tenantInfoProvider);
    final authState = ref.watch(authProvider);
    final strings = ErpStrings.of(context);

    final status = authState.eradSubscriptionStatus ?? 'active';
    final isExpiredOrReadOnly = authState.eradReadOnly || status == 'expired';
    final isSuspended = status == 'suspended' || status == 'cancelled';
    final statusTone = isSuspended
        ? ErpBadgeTone.danger
        : (isExpiredOrReadOnly ? ErpBadgeTone.warning : ErpBadgeTone.success);

    final enabledFeatures = authState.entitlements.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();
    final disabledFeatures = authState.entitlements.entries
        .where((e) => !e.value)
        .map((e) => e.key)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(ErpSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ErpSectionHeader(
            title: strings.subscriptionTitle,
            subtitle: tenantAsync.whenOrNull(
              data: (t) => '${t.name} · ${t.operatingMode}',
            ),
            trailing: ErpButton(
              label: strings.refresh,
              icon: Icons.refresh,
              variant: ErpButtonVariant.secondary,
              onPressed: () {
                ref.invalidate(tenantInfoProvider);
                ref.read(authProvider.notifier).refreshEradEntitlements();
              },
            ),
          ),
          const SizedBox(height: ErpSpacing.md),
          ErpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: ErpColors.primarySoftLight,
                        borderRadius: BorderRadius.circular(ErpRadius.md),
                      ),
                      child: const Icon(
                        Icons.workspace_premium_outlined,
                        color: ErpColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: ErpSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.t('ERAD Subscription Status', 'حالة الاشتراك في ERAD'),
                            style: ErpTypography.caption(context),
                          ),
                          const SizedBox(height: 2),
                          Text(status.toUpperCase(), style: ErpTypography.h1(context)),
                        ],
                      ),
                    ),
                    ErpBadge(label: status, tone: statusTone),
                  ],
                ),
                const SizedBox(height: ErpSpacing.sm),
                if (authState.eradExpiresAt != null)
                  Text(
                    strings.t(
                      'Expires: ${authState.eradExpiresAt} · Offline grace: ${authState.eradGracePeriodHours}h',
                      'تاريخ الانتهاء: ${authState.eradExpiresAt} · فترة السماح: ${authState.eradGracePeriodHours} ساعة',
                    ),
                    style: ErpTypography.caption(context),
                  ),
                if (isExpiredOrReadOnly) ...[
                  const SizedBox(height: ErpSpacing.sm),
                  Text(
                    strings.t(
                      'Read-only & export mode active. Submit a manual renewal request in ERAD to restore write operations.',
                      'الاشتراك منتهي (للقراءة والتصدير فقط). أرسل طلب تجديد يدوي في ERAD لاستعادة العمليات.',
                    ),
                    style: ErpTypography.caption(context).copyWith(color: ErpColors.warning),
                  ),
                ],
                const SizedBox(height: ErpSpacing.md),
                Text(
                  strings.t('Enabled Features', 'الميزات المفعّلة'),
                  style: ErpTypography.h2(context),
                ),
                const SizedBox(height: ErpSpacing.xs),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: enabledFeatures.isEmpty
                      ? [ErpBadge(label: strings.t('None', 'لا يوجد'), tone: ErpBadgeTone.neutral)]
                      : enabledFeatures
                          .map((k) => ErpBadge(label: k, tone: ErpBadgeTone.success))
                          .toList(),
                ),
                if (disabledFeatures.isNotEmpty) ...[
                  const SizedBox(height: ErpSpacing.sm),
                  Text(
                    strings.t('Disabled Features', 'الميزات المعطّلة'),
                    style: ErpTypography.h2(context),
                  ),
                  const SizedBox(height: ErpSpacing.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: disabledFeatures
                        .map((k) => ErpBadge(label: k, tone: ErpBadgeTone.neutral))
                        .toList(),
                  ),
                ],
                const SizedBox(height: ErpSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: ErpButton(
                    label: strings.t('Open ERAD Manual Renewal', 'فتح صفحة التجديد اليدوي في ERAD'),
                    icon: Icons.open_in_new,
                    variant: ErpButtonVariant.primary,
                    onPressed: () => _openEradRenewal(context, strings),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
