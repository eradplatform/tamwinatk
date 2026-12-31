import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../data/google_auth_service.dart';
import 'auth_provider.dart';
import 'widgets/blue_wave_auth.dart';
import 'widgets/google_auth_button.dart';

/// Responsive Tenant & Store Owner Registration screen styled with the Grocery Store
/// design language and connected to POST /api/v1/tenants/register.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _companyCtrl = TextEditingController();
  final _slugCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  StreamSubscription<String>? _googleTokens;

  @override
  void initState() {
    super.initState();
    GoogleAuthService.instance.ensureInitialized();
    _googleTokens = GoogleAuthService.instance.idTokens.listen(
      _registerWithGoogleIdToken,
      onError: _showGoogleError,
    );
  }

  @override
  void dispose() {
    _googleTokens?.cancel();
    _companyCtrl.dispose();
    _slugCtrl.dispose();
    _fullNameCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String _normalizeDigits(String raw) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    var out = raw.trim();
    for (var i = 0; i < ar.length; i++) {
      out = out.replaceAll(ar[i], '$i');
    }
    return out;
  }

  String? _validatePhone(String? value, ErpStrings strings) {
    final normalized = _normalizeDigits(value ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
    if (normalized.isEmpty) {
      return strings.t('Phone number is required', 'رقم الهاتف مطلوب');
    }
    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(normalized)) {
      return strings.t(
        'Enter a valid phone number (7-15 digits)',
        'أدخل رقم هاتف صحيح (7 إلى 15 رقماً)',
      );
    }
    return null;
  }

  void _syncSlug(String companyName) {
    final generated = companyName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    _slugCtrl.text = generated;
  }

  Future<void> _submit() async {
    if (ref.read(authProvider).isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await ref.read(authProvider.notifier).registerTenant(
          slug: _slugCtrl.text.trim(),
          companyName: _companyCtrl.text.trim(),
          adminFullName: _fullNameCtrl.text.trim(),
          adminUsername: _usernameCtrl.text.trim(),
          adminEmail: _emailCtrl.text.trim(),
          adminPassword: _passwordCtrl.text,
          phone: _normalizeDigits(_phoneCtrl.text),
        );
    if (ok && mounted && ref.read(authProvider).pendingApprovalNotice != null) {
      await _showPendingApprovalDialog();
    }
  }

  Future<(String phone, String storeName)?> _promptPhoneBeforeGoogleSignup(
    ErpStrings strings,
  ) async {
    final phoneCtrl = TextEditingController(text: _phoneCtrl.text.trim());
    final storeCtrl = TextEditingController(text: _companyCtrl.text.trim());
    final needsStore = _companyCtrl.text.trim().isEmpty;
    String? err;

    final result = await showDialog<(String, String)>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            strings.t('Complete Your Registration', 'إكمال بيانات التسجيل'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                strings.t(
                  'Please enter your phone number so the administrator can contact and activate your store.',
                  'يرجى إدخال رقم هاتفك لكي يتمكن فريق الإدارة من التواصل معك وتفعيل حساب متجرك.',
                ),
              ),
              const SizedBox(height: 14),
              if (needsStore) ...[
                TextField(
                  controller: storeCtrl,
                  decoration: InputDecoration(
                    labelText: strings.t('Store / Company Name', 'اسم المتجر / النشاط'),
                    prefixIcon: const Icon(Icons.storefront_outlined),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: phoneCtrl,
                autofocus: true,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: strings.t('Phone Number *', 'رقم الهاتف / الجوال *'),
                  hintText: '777000000',
                  prefixIcon: const Icon(Icons.phone_outlined),
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () {
                final vErr = _validatePhone(phoneCtrl.text, strings);
                if (vErr != null) {
                  setModalState(() => err = vErr);
                  return;
                }
                final normalized = _normalizeDigits(phoneCtrl.text);
                _phoneCtrl.text = normalized;
                if (storeCtrl.text.trim().isNotEmpty &&
                    _companyCtrl.text.trim().isEmpty) {
                  _companyCtrl.text = storeCtrl.text.trim();
                }
                Navigator.of(ctx).pop((normalized, storeCtrl.text.trim()));
              },
              child: Text(strings.t('Continue', 'متابعة')),
            ),
          ],
        ),
      ),
    );
    phoneCtrl.dispose();
    storeCtrl.dispose();
    return result;
  }

  /// Creates a store account from the Google identity, ensuring phone number & store name are captured.
  Future<void> _registerWithGoogleIdToken(String idToken) async {
    final strings = ErpStrings.of(context);
    String phone = _normalizeDigits(_phoneCtrl.text);
    String storeName = _companyCtrl.text.trim();

    if (_validatePhone(phone, strings) != null) {
      final prompted = await _promptPhoneBeforeGoogleSignup(strings);
      if (!mounted || prompted == null) return;
      phone = prompted.$1;
      if (prompted.$2.isNotEmpty) storeName = prompted.$2;
    }

    final ok = await ref.read(authProvider.notifier).registerWithGoogle(
          idToken,
          storeName: storeName,
          phone: phone,
        );
    if (ok && mounted && ref.read(authProvider).pendingApprovalNotice != null) {
      await _showPendingApprovalDialog();
    }
  }

  Future<void> _showPendingApprovalDialog() async {
    final strings = ErpStrings.of(context);
    final notice = ref.read(authProvider).pendingApprovalNotice ?? '';
    final needsEmailConfirm = notice.toLowerCase().contains('verify your email');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          needsEmailConfirm
              ? strings.t('Verify Your Email', 'تأكيد البريد الإلكتروني')
              : strings.t('Registration Pending Approval', 'الطلب بانتظار الموافقة'),
        ),
        content: Text(
          needsEmailConfirm
              ? strings.t(
                  'Your account has been created! Please check your email inbox and click the confirmation link, then sign in to submit your store for admin approval.',
                  'تم إنشاء حسابك بنجاح! يرجى فتح بريدك الإلكتروني والضغط على رابط التأكيد، ثم تسجيل الدخول لإرسال طلب المتجر لموافقة الإدارة.',
                )
              : strings.t(
                  'Your store registration has been submitted and is pending review by the platform administrator. You will be able to sign in once approved.',
                  'تم إرسال طلب تسجيل متجرك بنجاح وهو الآن قيد المراجعة من قبل إدارة المنصة. ستتمكن من تسجيل الدخول فور الموافقة على الطلب.',
                ),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              if (mounted) context.go('/login');
            },
            child: Text(strings.t('Back to Login', 'العودة لتسجيل الدخول')),
          ),
        ],
      ),
    );
  }

  void _showGoogleError(Object error) {
    if (!mounted) return;
    final message = ErpStrings.of(context).t(
      'Google sign-up failed. Please try again.',
      'فشل التسجيل عبر Google. يرجى المحاولة مرة أخرى.',
    );
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _navigateToLogin() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/login');
    } else {
      Navigator.of(context).pop();
    }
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
          final content = _buildCreateAccountBody(
            context: context,
            auth: auth,
            strings: strings,
            locale: locale,
          );

          return Scaffold(
            resizeToAvoidBottomInset: true,
            body: BlueGradientBackdrop(
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 460,
                        minHeight: constraints.maxHeight -
                            MediaQuery.paddingOf(context).vertical -
                            40,
                      ),
                      child: content,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCreateAccountBody({
    required BuildContext context,
    required AuthState auth,
    required ErpStrings strings,
    required Locale locale,
  }) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const TamwinatakBrandMark(
                size: 30,
                showWordmark: true,
                showTagline: false,
                onDarkBackground: true,
              ),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  ref.read(localeProvider.notifier).state =
                      locale.languageCode == 'en'
                          ? const Locale('ar')
                          : const Locale('en');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
          const SizedBox(height: 22),
          Text(
            strings.t('Create Your Account', 'إنشاء حسابك'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 18),
          BlueUnderlineField(
            controller: _companyCtrl,
            label: strings.t('Store / Company Name', 'اسم المتجر أو الشركة'),
            prefixIcon: Icons.storefront_outlined,
            darkSurface: true,
            enabled: !auth.isLoading,
            onChanged: (v) {
              if (_slugCtrl.text.trim().isEmpty) _syncSlug(v);
            },
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return strings.t('Store name is required', 'اسم المتجر مطلوب');
              }
              if (_slugCtrl.text.trim().isEmpty) _syncSlug(v);
              return null;
            },
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _slugCtrl,
            label: strings.t('Store Code Slug (e.g. fresh-mart)', 'معرف المتجر المختصر'),
            prefixIcon: Icons.tag_outlined,
            darkSurface: true,
            enabled: !auth.isLoading,
            validator: (v) {
              final trimmed = v?.trim() ?? '';
              if (!RegExp(r'^[a-z0-9-]+$').hasMatch(trimmed)) {
                return strings.t(
                  'Lowercase letters, numbers, and hyphens only',
                  'أحرف إنجليزية صغيرة وأرقام وشرطات فقط',
                );
              }
              return null;
            },
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _fullNameCtrl,
            label: strings.t('Full Name', 'الاسم الكامل للمالك'),
            prefixIcon: Icons.badge_outlined,
            darkSurface: true,
            enabled: !auth.isLoading,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? strings.t('Full name is required', 'الاسم الكامل مطلوب')
                : null,
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _usernameCtrl,
            label: strings.t('Admin Username', 'اسم مستخدم المدير'),
            prefixIcon: Icons.person_outline_rounded,
            darkSurface: true,
            enabled: !auth.isLoading,
            validator: (v) => (v == null || v.trim().isEmpty)
                ? strings.t('Username is required', 'اسم المستخدم مطلوب')
                : null,
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _phoneCtrl,
            label: strings.t('Phone Number', 'رقم الهاتف / الجوال'),
            prefixIcon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
            darkSurface: true,
            enabled: !auth.isLoading,
            validator: (v) => _validatePhone(v, strings),
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _emailCtrl,
            label: strings.t('Email Address', 'البريد الإلكتروني'),
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            darkSurface: true,
            enabled: !auth.isLoading,
            validator: (v) {
              final trimmed = v?.trim() ?? '';
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
                return strings.t('Enter a valid email address', 'أدخل بريداً إلكترونياً صحيحاً');
              }
              return null;
            },
          ),
          const SizedBox(height: 10),
          BlueUnderlineField(
            controller: _passwordCtrl,
            label: strings.t('Password (min 8 chars)', 'كلمة المرور (8 أحرف على الأقل)'),
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: _obscure,
            darkSurface: true,
            textInputAction: TextInputAction.done,
            enabled: !auth.isLoading,
            onToggleObscure: () => setState(() => _obscure = !_obscure),
            onFieldSubmitted: (_) => _submit(),
            validator: (v) => (v == null || v.length < 8)
                ? strings.t('Password must be at least 8 characters', 'كلمة المرور 8 أحرف على الأقل')
                : null,
          ),
          if (auth.error != null) ...[
            const SizedBox(height: 10),
            Text(
              auth.error!,
              style: const TextStyle(color: Color(0xFFFFE0E0), fontSize: 12),
            ),
          ],
          const SizedBox(height: 22),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: BluePillButton(
              label: strings.t('Sign up', 'إنشاء الحساب'),
              isLoading: auth.isLoading,
              onPressed: _submit,
              minWidth: 160,
            ),
          ),
          if (GoogleAuthService.instance.available) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.3), height: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    strings.t('OR', 'أو'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12),
                  ),
                ),
                Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.3), height: 1)),
              ],
            ),
            const SizedBox(height: 14),
            GoogleAuthButton(
              label: strings.t('Sign up with Google', 'التسجيل باستخدام Google'),
              webText: 'signup',
            ),
          ],
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                strings.t('Already have an account? ', 'لديك حساب بالفعل؟ '),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 12.5,
                ),
              ),
              GestureDetector(
                onTap: _navigateToLogin,
                child: Text(
                  strings.t('Sign in', 'تسجيل الدخول'),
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
        ],
      ),
    );
  }
}
