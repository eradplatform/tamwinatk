import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'platform_admin_provider.dart';

class PlatformDashboardScreen extends ConsumerWidget {
  const PlatformDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ErpStrings.of(context);
    final asyncDash = ref.watch(platformDashboardProvider);
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 1200 ? 4 : (width >= 700 ? 2 : 2);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: () async {
          invalidatePlatformAdminCache();
          ref.invalidate(platformDashboardProvider);
        },
        child: ListView(
          padding: const EdgeInsets.all(ErpSpacing.lg),
          children: [
            PlatformPageHeader(
              title: strings.t('SaaS Platform Dashboard', 'لوحة تحكم منصة الاشتراكات'),
              subtitle: strings.t(
                'Accounts, approvals, subscriptions, and collected SaaS revenue',
                'ملخص الحسابات، طلبات التسجيل، الاشتراكات، والتحصيلات المالية',
              ),
              actions: [
                ErpButton(
                  label: strings.t('Refresh', 'تحديث'),
                  icon: Icons.refresh_rounded,
                  variant: ErpButtonVariant.secondary,
                  onPressed: () {
                    invalidatePlatformAdminCache();
                    ref.invalidate(platformDashboardProvider);
                  },
                ),
              ],
            ),
            const SizedBox(height: ErpSpacing.md),
            asyncDash.when(
              loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
              error: (e, _) => ErpErrorState(
                title: strings.t('Unable to load platform dashboard', 'تعذر تحميل لوحة المنصة'),
                message: e.toString(),
                onRetry: () {
                  invalidatePlatformAdminCache();
                  ref.invalidate(platformDashboardProvider);
                },
              ),
              data: (data) {
                final upcoming = (data['upcomingExpirations'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
                final recentRegs = (data['recentRegistrations'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();

                final kpis = [
                  _Kpi(strings.t('Total Accounts', 'إجمالي الحسابات'), '${data['totalAccounts'] ?? 0}', Icons.storefront_outlined, '/platform-admin/customers', ErpBadgeTone.info),
                  _Kpi(strings.t('Pending Approvals', 'طلبات بانتظار الموافقة'), '${data['pendingRegistrations'] ?? 0}', Icons.pending_actions_rounded, '/platform-admin/registrations', ErpBadgeTone.warning),
                  _Kpi(strings.t('Approved Customers', 'العملاء المعتمدون'), '${data['approvedCustomers'] ?? 0}', Icons.verified_outlined, '/platform-admin/customers', ErpBadgeTone.success),
                  _Kpi(strings.t('Active Subscriptions', 'الاشتراكات النشطة'), '${data['activeSubscriptions'] ?? 0}', Icons.card_membership_rounded, '/platform-admin/subscriptions', ErpBadgeTone.primary),
                  _Kpi(strings.t('Expired Subscriptions', 'الاشتراكات المنتهية'), '${data['expiredSubscriptions'] ?? 0}', Icons.timer_off_outlined, '/platform-admin/subscriptions', ErpBadgeTone.danger),
                  _Kpi(strings.t('Suspended Accounts', 'الحسابات الموقوفة'), '${data['suspendedAccounts'] ?? 0}', Icons.block_rounded, '/platform-admin/customers', ErpBadgeTone.danger),
                  _Kpi(strings.t('Collected Payments', 'إجمالي المدفوعات المحصلة'), fmtMoney(data['totalCollectedPayments']), Icons.payments_outlined, '/platform-admin/payments', ErpBadgeTone.success),
                  _Kpi(strings.t('Expiring Soon (14d)', 'تنتهي قريباً (14 يوم)'), '${upcoming.length}', Icons.event_busy_outlined, '/platform-admin/subscriptions', ErpBadgeTone.warning),
                ];

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: kpis.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: width < 600 ? 1.55 : 2.1,
                      ),
                      itemBuilder: (_, idx) {
                        final k = kpis[idx];
                        return ErpCard(
                          onTap: () => context.go(k.route),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(k.label, style: ErpTypography.caption(context), maxLines: 1, overflow: TextOverflow.ellipsis),
                                  ),
                                  Icon(k.icon, size: 18, color: ErpColors.primaryOf(context)),
                                ],
                              ),
                              Text(k.value, style: ErpTypography.h1(context)),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: ErpSpacing.lg),
                    ErpCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(strings.t('Upcoming Subscription Expirations (14 Days)', 'الاشتراكات القريبة من الانتهاء (14 يوماً)'), style: ErpTypography.h3(context)),
                          const SizedBox(height: ErpSpacing.sm),
                          if (upcoming.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(strings.t('No subscriptions expiring in the next 14 days', 'لا توجد اشتراكات تنتهي خلال 14 يوماً'), style: ErpTypography.caption(context)),
                            )
                          else
                            ErpDataTable<Map<String, dynamic>>(
                              rows: upcoming,
                              columns: [
                                ErpColumn(label: strings.t('Customer', 'العميل'), cellBuilder: (r) => Text((r['saas_tenants']?['store_name'] ?? '—').toString())),
                                ErpColumn(label: strings.t('Plan', 'الباقة'), cellBuilder: (r) => Text((r['saas_plans']?['name_ar'] ?? r['saas_plans']?['name'] ?? '—').toString())),
                                ErpColumn(label: strings.t('Expires At', 'تاريخ الانتهاء'), cellBuilder: (r) => Text(fmtDate(r['expires_at']))),
                                ErpColumn(label: strings.t('Payment', 'حالة الدفع'), cellBuilder: (r) => ErpBadge(label: (r['payment_status'] ?? 'UNPAID').toString(), tone: r['payment_status'] == 'PAID' ? ErpBadgeTone.success : ErpBadgeTone.warning)),
                              ],
                              onRowTap: (_) => context.go('/platform-admin/subscriptions'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ErpSpacing.md),
                    ErpCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(strings.t('Recent Registrations', 'أحدث طلبات التسجيل'), style: ErpTypography.h3(context)),
                          const SizedBox(height: ErpSpacing.sm),
                          if (recentRegs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(strings.t('No registrations yet', 'لا توجد طلبات تسجيل بعد'), style: ErpTypography.caption(context)),
                            )
                          else
                            ErpDataTable<Map<String, dynamic>>(
                              rows: recentRegs,
                              columns: [
                                ErpColumn(label: strings.t('Store', 'المتجر'), cellBuilder: (r) => Text((r['store_name'] ?? '—').toString())),
                                ErpColumn(label: strings.t('Email', 'البريد'), cellBuilder: (r) => Text((r['email'] ?? '—').toString())),
                                ErpColumn(label: strings.t('Status', 'الحالة'), cellBuilder: (r) => ErpBadge(label: (r['status'] ?? 'PENDING_APPROVAL').toString(), tone: r['status'] == 'PENDING_APPROVAL' ? ErpBadgeTone.warning : (r['status'] == 'REJECTED' ? ErpBadgeTone.danger : ErpBadgeTone.success))),
                                ErpColumn(label: strings.t('Created', 'تاريخ الإنشاء'), cellBuilder: (r) => Text(fmtDate(r['created_at']))),
                              ],
                              onRowTap: (_) => context.go('/platform-admin/registrations'),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Kpi {
  final String label;
  final String value;
  final IconData icon;
  final String route;
  final ErpBadgeTone tone;
  const _Kpi(this.label, this.value, this.icon, this.route, this.tone);
}
