import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import 'auth_provider.dart';

/// Screen enforcing voluntary or mandatory password updates via `POST /auth/change-password`.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(ErpStrings strings) async {
    setState(() => _localError = null);
    if (_newCtrl.text.length < 8) {
      setState(() => _localError = strings.t('Password must be at least 8 characters.', 'يجب أن تكون كلمة المرور ٨ أحرف على الأقل.'));
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _localError = strings.t('New passwords do not match.', 'كلمتا المرور غير متطابقتين.'));
      return;
    }
    final ok = await ref
        .read(authProvider.notifier)
        .changePassword(_currentCtrl.text, _newCtrl.text);
    if (!mounted) return;
    if (ok) {
      ErpToast.show(context, strings.passwordUpdated, tone: ErpBadgeTone.success);
      context.go('/dashboard');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final strings = ErpStrings.of(context);
    final errText = _localError ?? auth.error;

    return Scaffold(
      backgroundColor: ErpColors.canvas(context),
      body: SafeArea(
        child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(ErpSpacing.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ErpCard(
              padding: const EdgeInsets.all(ErpSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.lock_reset, color: ErpColors.primary, size: 26),
                      const SizedBox(width: ErpSpacing.xs),
                      Expanded(
                        child: Text(strings.changePassword, style: ErpTypography.h1(context)),
                      ),
                      if (auth.mustChangePassword)
                        ErpBadge(
                          label: strings.t('Required', 'مطلوب'),
                          tone: ErpBadgeTone.warning,
                        ),
                    ],
                  ),
                  if (auth.mustChangePassword) ...[
                    const SizedBox(height: ErpSpacing.xs),
                    Text(strings.mustChangePasswordNotice, style: ErpTypography.caption(context)),
                  ],
                  const SizedBox(height: ErpSpacing.md),
                  ErpTextField(
                    label: strings.currentPassword,
                    controller: _currentCtrl,
                    obscureText: true,
                    prefixIcon: Icons.lock_outline,
                  ),
                  const SizedBox(height: ErpSpacing.sm),
                  ErpTextField(
                    label: strings.newPassword,
                    controller: _newCtrl,
                    obscureText: true,
                    prefixIcon: Icons.vpn_key_outlined,
                  ),
                  const SizedBox(height: ErpSpacing.sm),
                  ErpTextField(
                    label: strings.confirmPassword,
                    controller: _confirmCtrl,
                    obscureText: true,
                    prefixIcon: Icons.check_circle_outline,
                    onSubmitted: (_) => _submit(strings),
                  ),
                  if (errText != null) ...[
                    const SizedBox(height: ErpSpacing.sm),
                    Text(errText, style: const TextStyle(color: ErpColors.danger, fontSize: 12)),
                  ],
                  const SizedBox(height: ErpSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!auth.mustChangePassword) ...[
                        ErpButton(
                          label: strings.t('Cancel', 'إلغاء'),
                          variant: ErpButtonVariant.secondary,
                          onPressed: () => context.go('/dashboard'),
                        ),
                        const SizedBox(width: ErpSpacing.xs),
                      ] else ...[
                        ErpButton(
                          label: strings.signOut,
                          variant: ErpButtonVariant.ghost,
                          onPressed: () => ref.read(authProvider.notifier).logout(),
                        ),
                        const SizedBox(width: ErpSpacing.xs),
                      ],
                      ErpButton(
                        label: strings.changePassword,
                        isLoading: auth.isLoading,
                        onPressed: () => _submit(strings),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
