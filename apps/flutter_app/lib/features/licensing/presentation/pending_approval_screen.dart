import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../../auth/presentation/auth_provider.dart';

class PendingApprovalScreen extends ConsumerStatefulWidget {
  const PendingApprovalScreen({super.key});

  @override
  ConsumerState<PendingApprovalScreen> createState() => _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends ConsumerState<PendingApprovalScreen> {
  bool _checking = false;

  Future<void> _refresh() async {
    setState(() => _checking = true);
    final roleCode = await ref.read(authProvider.notifier).refreshPendingApprovalStatus();
    if (!mounted) return;
    setState(() => _checking = false);
    if (roleCode == 'NEEDS_ACTIVATION') {
      context.go('/activate');
    } else if (roleCode == 'SUPER_ADMIN') {
      context.go('/dashboard');
    } else if (roleCode == 'PLATFORM_ADMIN') {
      context.go('/platform-admin/dashboard');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final auth = ref.watch(authProvider);

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ErpCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Center(child: TamwinatakBrandMark(size: 48, showWordmark: true, showTagline: true)),
                  const SizedBox(height: 16),
                  const Icon(Icons.hourglass_top_rounded, size: 46, color: ErpColors.warning),
                  const SizedBox(height: 12),
                  Text(
                    strings.t('Account Pending Approval', 'الحساب بانتظار موافقة الإدارة'),
                    style: ErpTypography.h2(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    strings.t(
                      'Your Google registration (${auth.username ?? ''}) has been submitted. Please wait for the platform administrator to approve your store and issue an activation code.',
                      'تم إرسال طلب التسجيل (${auth.username ?? ''}) بنجاح. يرجى انتظار موافقة مسؤول المنصة وإصدار رمز التفعيل لمتجرك.',
                    ),
                    style: ErpTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  ErpButton(
                    label: strings.t('Check Approval Status', 'التحقق من حالة الموافقة'),
                    icon: Icons.refresh_rounded,
                    isLoading: _checking,
                    onPressed: _refresh,
                  ),
                  const SizedBox(height: 8),
                  ErpButton(
                    label: strings.t('I Have an Activation Code', 'لدي رمز تفعيل'),
                    variant: ErpButtonVariant.secondary,
                    onPressed: () => context.go('/activate'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await ref.read(authProvider.notifier).logout();
                      if (context.mounted) context.go('/login');
                    },
                    child: Text(strings.t('Sign Out', 'تسجيل الخروج')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
