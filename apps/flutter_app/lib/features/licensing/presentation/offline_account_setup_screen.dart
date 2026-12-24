import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../../auth/presentation/auth_provider.dart';

/// One-time setup screen shown after first-time online activation so the store
/// owner creates a local username and password for 100% offline login.
class OfflineAccountSetupScreen extends ConsumerStatefulWidget {
  const OfflineAccountSetupScreen({super.key});

  @override
  ConsumerState<OfflineAccountSetupScreen> createState() =>
      _OfflineAccountSetupScreenState();
}

class _OfflineAccountSetupScreenState
    extends ConsumerState<OfflineAccountSetupScreen> {
  late final TextEditingController _usernameCtrl;
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final email = ref.read(authProvider).username?.trim() ?? '';
    final defaultUser =
        email.contains('@') ? email.split('@').first : (email.isNotEmpty ? email : 'owner');
    _usernameCtrl = TextEditingController(text: defaultUser);
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final strings = ErpStrings.of(context);
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;

    if (username.length < 3) {
      setState(() {
        _error = strings.t(
          'Username must be at least 3 characters',
          'اسم المستخدم يجب أن يكون 3 أحرف على الأقل',
        );
      });
      return;
    }
    if (password.length < 4) {
      setState(() {
        _error = strings.t(
          'Password must be at least 4 characters',
          'كلمة المرور يجب أن تكون 4 أحرف على الأقل',
        );
      });
      return;
    }
    if (password != confirm) {
      setState(() {
        _error = strings.t(
          'Passwords do not match',
          'كلمتا المرور غير متطابقتين',
        );
      });
      return;
    }

    ref.read(authProvider.notifier).completeOfflineSetup(
          username: username,
          password: password,
        );
    if (mounted) {
      context.go('/dashboard');
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ErpCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: TamwinatakBrandMark(
                      size: 52,
                      showWordmark: true,
                      showTagline: true,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Icon(
                    Icons.offline_pin_outlined,
                    size: 42,
                    color: ErpColors.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    strings.t(
                      'Create Offline Login Account',
                      'إنشاء حساب الدخول بدون إنترنت',
                    ),
                    style: ErpTypography.h2(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.t(
                      'Your license is activated on this device. Create a local username and password so you can sign in anytime without internet.',
                      'تم تفعيل الترخيص على هذا الجهاز بنجاح. أنشئ اسم مستخدم وكلمة مرور محلية لتتمكن من تسجيل الدخول والعمل بدون إنترنت في أي وقت.',
                    ),
                    style: ErpTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  ErpTextField(
                    label: strings.t('Offline Username *', 'اسم المستخدم المحلي *'),
                    controller: _usernameCtrl,
                    prefixIcon: Icons.person_outline,
                  ),
                  const SizedBox(height: 12),
                  ErpTextField(
                    label: strings.t('Offline Password *', 'كلمة المرور المحلية *'),
                    controller: _passwordCtrl,
                    obscureText: true,
                    prefixIcon: Icons.lock_outline,
                  ),
                  const SizedBox(height: 12),
                  ErpTextField(
                    label: strings.t('Confirm Password *', 'تأكيد كلمة المرور *'),
                    controller: _confirmCtrl,
                    obscureText: true,
                    prefixIcon: Icons.lock_outline,
                    onSubmitted: (_) => _save(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: ErpTypography.caption(context).copyWith(
                        color: ErpColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 18),
                  ErpButton(
                    label: strings.t('Save & Open System', 'حفظ والدخول للنظام'),
                    icon: Icons.check_circle_outline,
                    onPressed: _save,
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
