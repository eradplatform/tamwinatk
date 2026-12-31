import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import 'auth_provider.dart';
import 'widgets/blue_wave_auth.dart';
import 'widgets/grocery_login_theme.dart';
import '../data/google_auth_service.dart';
import 'widgets/google_auth_button.dart';

/// Responsive multi-platform Grocery Store Login Screen:
/// - Mobile portrait (< 600px): exact 350x818 visual reference layout
/// - Tablet portrait (600..899px): centered portrait card sized to viewport
/// - Mobile landscape & Desktop/Web (>= 900px or short landscape): organic split-screen layout
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _rememberMe = false;
  bool _obscurePassword = true;
  StreamSubscription<String>? _googleTokens;

  @override
  void initState() {
    super.initState();
    GoogleAuthService.instance.ensureInitialized();
    _googleTokens = GoogleAuthService.instance.idTokens.listen(
      _signInWithGoogleIdToken,
      onError: _showGoogleError,
    );
  }

  @override
  void dispose() {
    _googleTokens?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Sends the Google ID token to the backend and stores the returned session.
  Future<void> _signInWithGoogleIdToken(String idToken) async {
    await ref.read(authProvider.notifier).loginWithGoogle(idToken);
  }

  void _showGoogleError(Object error) {
    if (!mounted) return;
    final message = ErpStrings.of(context).t(
      'Google sign-in failed. Please try again.',
      'فشل تسجيل الدخول عبر Google. يرجى المحاولة مرة أخرى.',
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String? _validateEmailOrUsername(String? value, ErpStrings strings) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return strings.t(
        'Please enter your email or username',
        'يرجى إدخال البريد الإلكتروني أو اسم المستخدم',
      );
    }
    if (trimmed.contains('@')) {
      final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
      if (!emailPattern.hasMatch(trimmed)) {
        return strings.t('Enter a valid email address', 'أدخل بريداً إلكترونياً صحيحاً');
      }
    }
    return null;
  }

  String? _validatePassword(String? value, ErpStrings strings) {
    if (value == null || value.isEmpty) {
      return strings.t('Please enter your password', 'يرجى إدخال كلمة المرور');
    }
    if (value.length < 4) {
      return strings.t(
        'Password must be at least 4 characters',
        'كلمة المرور يجب أن تكون 4 أحرف على الأقل',
      );
    }
    return null;
  }

  Future<void> _submit() async {
    if (ref.read(authProvider).isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    await ref.read(authProvider.notifier).login(
          _emailController.text.trim(),
          _passwordController.text,
          rememberMe: _rememberMe,
        );
  }

  Future<void> _openForgotPasswordDialog(ErpStrings strings) async {
    final identityCtrl = TextEditingController(text: _emailController.text.trim());
    final tokenCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    bool hasTokenStep = false;
    bool busy = false;
    String? dialogMsg;

    await showErpDialog<void>(
      context: context,
      title: strings.forgotPassword,
      subtitle: strings.t(
        'Request a reset token and set a new password',
        'اطلب رمز إعادة التعيين وقم بتعيين كلمة مرور جديدة',
      ),
      maxWidth: 420,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ErpTextField(
              label: strings.t('Email Address', 'البريد الإلكتروني'),
              controller: identityCtrl,
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            if (hasTokenStep) ...[
              const SizedBox(height: ErpSpacing.sm),
              ErpTextField(
                label: strings.t('Reset Code (from Email)', 'رمز التحقق (من البريد الإلكتروني)'),
                controller: tokenCtrl,
                prefixIcon: Icons.vpn_key_outlined,
              ),
              const SizedBox(height: ErpSpacing.sm),
              ErpTextField(
                label: strings.newPassword,
                controller: newPassCtrl,
                obscureText: true,
                prefixIcon: Icons.lock_outline,
              ),
            ],
            if (dialogMsg != null) ...[
              const SizedBox(height: ErpSpacing.sm),
              Text(dialogMsg!, style: ErpTypography.caption(ctx)),
            ],
            const SizedBox(height: ErpSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!hasTokenStep)
                  ErpButton(
                    label: strings.t('Request Token', 'طلب الرمز'),
                    isLoading: busy,
                    onPressed: () async {
                      setModalState(() => busy = true);
                      final res = await ref
                          .read(authProvider.notifier)
                          .forgotPassword(identityCtrl.text.trim());
                      if (!ctx.mounted) return;
                      setModalState(() {
                        busy = false;
                        if (res != null && res['sent'] == true) {
                          hasTokenStep = true;
                          dialogMsg = strings.t(
                            'Reset code/link sent to ${identityCtrl.text.trim()}. Enter the code from your email and your new password.',
                            'تم إرسال رمز/رابط إعادة التعيين إلى ${identityCtrl.text.trim()}. أدخل الرمز من بريدك وكلمة المرور الجديدة.',
                          );
                        } else {
                          dialogMsg = ref.read(authProvider).error ??
                              strings.t('Failed to send reset email', 'تعذر إرسال رسالة الاستعادة');
                        }
                      });
                    },
                  )
                else
                  ErpButton(
                    label: strings.t('Reset Password', 'إعادة التعيين'),
                    isLoading: busy,
                    onPressed: () async {
                      if (newPassCtrl.text.length < 8) {
                        setModalState(
                          () => dialogMsg = strings.t('Minimum 8 characters', '٨ أحرف على الأقل'),
                        );
                        return;
                      }
                      setModalState(() => busy = true);
                      final ok = await ref
                          .read(authProvider.notifier)
                          .resetPassword(
                            tokenCtrl.text.trim(),
                            newPassCtrl.text,
                            email: identityCtrl.text.trim(),
                          );
                      if (!ctx.mounted) return;
                      setModalState(() => busy = false);
                      if (ok) {
                        Navigator.of(ctx).pop();
                        if (mounted) {
                          ErpToast.show(context, strings.passwordUpdated, tone: ErpBadgeTone.success);
                        }
                      } else {
                        setModalState(() => dialogMsg = ref.read(authProvider).error);
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _navigateToRegister() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/register');
    } else {
      Navigator.of(context).pushNamed('/register');
    }
  }

  void _toggleLocale(Locale locale) {
    ref.read(localeProvider.notifier).state =
        locale.languageCode == 'en' ? const Locale('ar') : const Locale('en');
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final strings = ErpStrings.of(context);
    final locale = ref.watch(localeProvider);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final card = _buildSignInCard(
            context: context,
            auth: auth,
            strings: strings,
            locale: locale,
            minHeight: constraints.maxHeight,
          );

          return Scaffold(
            backgroundColor: BlueAuthPalette.lightCanvas,
            resizeToAvoidBottomInset: true,
            body: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: card,
            ),
          );
        },
      ),
    );
  }

  Widget _buildSignInCard({
    required BuildContext context,
    required AuthState auth,
    required ErpStrings strings,
    required Locale locale,
    required double minHeight,
  }) {
    final topPad = MediaQuery.paddingOf(context).top + 10;
    final bottomPad = MediaQuery.paddingOf(context).bottom + 10;

    return Container(
      color: BlueAuthPalette.lightCanvas,
      constraints: BoxConstraints(minHeight: minHeight),
      child: IntrinsicHeight(
        child: Column(
          mainAxisSize: MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Blue Wave Header (same across phone, desktop, web, iOS)
            SizedBox(
              height: 210,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: BlueTopWavePainter(
                        isRtl: Directionality.of(context) == TextDirection.rtl ||
                            locale.languageCode == 'ar',
                      ),
                    ),
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(24, topPad, 24, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const TamwinatakBrandMark(
                                  size: 32,
                                  showWordmark: true,
                                  showTagline: false,
                                  onDarkBackground: true,
                                ),
                                InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () => _toggleLocale(locale),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      locale.languageCode == 'en' ? 'عربي' : 'EN',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Text(
                              strings.t('Hello,\nSign in!', 'مرحباً،\nسجل الدخول!'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                height: 1.18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Middle Form Area (same phone card width centered cleanly on larger viewports)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                  child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BlueUnderlineField(
                      controller: _emailController,
                      label: strings.t(
                        'Enter your Email',
                        'أدخل بريدك الإلكتروني',
                      ),
                      prefixIcon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      enabled: !auth.isLoading,
                      validator: (v) => _validateEmailOrUsername(v, strings),
                    ),
                    const SizedBox(height: 14),
                    BlueUnderlineField(
                      controller: _passwordController,
                      label: strings.t('Password', 'كلمة المرور'),
                      prefixIcon: Icons.lock_outline_rounded,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      enabled: !auth.isLoading,
                      onToggleObscure: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      validator: (v) => _validatePassword(v, strings),
                      onFieldSubmitted: (_) => _submit(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Checkbox(
                          value: _rememberMe,
                          activeColor: BlueAuthPalette.blueMid,
                          visualDensity: VisualDensity.compact,
                          onChanged: (v) =>
                              setState(() => _rememberMe = v ?? false),
                        ),
                        Text(
                          strings.t('Remember me', 'تذكرني'),
                          style: const TextStyle(
                            color: BlueAuthPalette.fieldHintDark,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                    if (auth.error != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: GroceryLoginColors.googleRed.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: GroceryLoginColors.googleRed.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              size: 16,
                              color: GroceryLoginColors.googleRed,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                auth.error!,
                                style: const TextStyle(
                                  color: GroceryLoginColors.googleRed,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: BluePillButton(
                            label: strings.t('Sign In', 'تسجيل الدخول'),
                            isLoading: auth.isLoading,
                            onPressed: _submit,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: TextButton(
                            onPressed: () => _openForgotPasswordDialog(strings),
                            child: Text(
                              strings.t('Forgot Password?', 'نسيت كلمة المرور؟'),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: BlueAuthPalette.fieldHintDark,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (GoogleAuthService.instance.available) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Expanded(
                            child: Divider(color: Color(0xFFC8D4E5), height: 1),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              strings.t('OR', 'أو'),
                              style: const TextStyle(
                                color: BlueAuthPalette.fieldHintDark,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const Expanded(
                            child: Divider(color: Color(0xFFC8D4E5), height: 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      GoogleAuthButton(
                        label: strings.t(
                          'Continue with Google',
                          'المتابعة باستخدام Google',
                        ),
                      ),
                    ],
                    if (BiometricAuthService.instance.hasEnrolledBiometricSession()) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => ref.read(authProvider.notifier).loginWithBiometric(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: BlueAuthPalette.blueDeep,
                          side: const BorderSide(
                            color: BlueAuthPalette.blueMid,
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.fingerprint_rounded, size: 22),
                        label: Text(
                          strings.t(
                            'Unlock with Fingerprint',
                            'الدخول بالبصمة',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
                ),
              ),
            ),

            // Bottom Blue Wave Footer (unified across all platforms)
            SizedBox(
              height: 135,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: BlueBottomWavePainter()),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: bottomPad,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              strings.t(
                                "Don't have account? ",
                                'ليس لديك حساب؟ ',
                              ),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 12.5,
                              ),
                            ),
                            GestureDetector(
                              onTap: _navigateToRegister,
                              child: Text(
                                strings.t('Sign up', 'سجل الآن'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  decoration: TextDecoration.underline,
                                  decorationColor: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        TextButton.icon(
                          onPressed: () => context.go('/activate'),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white.withValues(alpha: 0.9),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(Icons.key_rounded, size: 14),
                          label: Text(
                            strings.t(
                              'Activate Device (Offline License)',
                              'تفعيل الجهاز (الترخيص المحلي)',
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
