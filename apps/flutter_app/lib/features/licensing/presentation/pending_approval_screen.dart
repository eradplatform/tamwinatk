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
  final _phoneCtrl = TextEditingController();
  bool _checking = false;
  bool _savingPhone = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _savePhone(ErpStrings strings) async {
    final cleaned = _phoneCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(cleaned)) {
      ErpToast.show(
        context,
        strings.t(
          'Enter a valid phone number (7-15 digits)',
          'أدخل رقم هاتف صحيح (7 إلى 15 رقماً)',
        ),
        tone: ErpBadgeTone.warning,
      );
      return;
    }
    setState(() => _savingPhone = true);
    final ok = await ref
        .read(authProvider.notifier)
        .submitPendingRegistrationPhone(_phoneCtrl.text.trim());
    if (!mounted) return;
    setState(() => _savingPhone = false);
    if (ok) {
      ErpToast.show(
        context,
        strings.t('Phone number saved', 'تم حفظ رقم الهاتف بنجاح'),
        tone: ErpBadgeTone.success,
      );
    } else {
      ErpToast.show(
        context,
        ref.read(authProvider).error ??
            strings.t('Failed to save phone', 'تعذر حفظ رقم الهاتف'),
        tone: ErpBadgeTone.danger,
      );
    }
  }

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
    final savedPhone = (auth.phone ?? '').trim();
    final missingPhone = savedPhone.isEmpty;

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
                      'Your registration (${auth.username ?? ''}) has been submitted. Please wait for the platform administrator to approve your store and issue an activation code.',
                      'تم إرسال طلب التسجيل (${auth.username ?? ''}) بنجاح. يرجى انتظار موافقة مسؤول المنصة وإصدار رمز التفعيل لمتجرك.',
                    ),
                    style: ErpTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                  if (missingPhone) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: ErpColors.primaryOf(context).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(ErpRadius.md),
                        border: Border.all(
                          color: ErpColors.primaryOf(context).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            strings.t(
                              'Add Your Phone Number for Activation Contact',
                              'أدخل رقم هاتفك للتواصل وتفعيل الحساب',
                            ),
                            style: ErpTypography.h3(context),
                          ),
                          const SizedBox(height: 8),
                          ErpTextField(
                            controller: _phoneCtrl,
                            label: strings.t('Phone Number *', 'رقم الهاتف / الجوال *'),
                            hintText: '777000000',
                            prefixIcon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                          ),
                          const SizedBox(height: 10),
                          ErpButton(
                            label: strings.t('Save Phone Number', 'حفظ رقم الهاتف'),
                            icon: Icons.save_outlined,
                            isLoading: _savingPhone,
                            onPressed: _savingPhone ? null : () => _savePhone(strings),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    Center(
                      child: ErpBadge(
                        icon: Icons.phone_outlined,
                        label: savedPhone,
                        tone: ErpBadgeTone.info,
                      ),
                    ),
                  ],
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
