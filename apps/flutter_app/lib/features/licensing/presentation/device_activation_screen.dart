import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/licensing/signed_license_service.dart';
import '../../../core/sync/supabase_sync_service.dart';
import '../../../core/widgets/tamwinatak_brand_mark.dart';
import '../../auth/presentation/auth_provider.dart';

class DeviceActivationScreen extends ConsumerStatefulWidget {
  const DeviceActivationScreen({super.key});

  @override
  ConsumerState<DeviceActivationScreen> createState() => _DeviceActivationScreenState();
}

class _DeviceActivationScreenState extends ConsumerState<DeviceActivationScreen> {
  final _codeCtrl = TextEditingController();
  final _deviceNameCtrl = TextEditingController(text: 'POS Terminal 1');
  final _usernameCtrl = TextEditingController(text: 'owner');
  final _passwordCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final signedInUser = ref.read(authProvider).username?.trim();
    if (signedInUser != null && signedInUser.isNotEmpty) {
      _usernameCtrl.text = signedInUser;
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _deviceNameCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final strings = ErpStrings.of(context);
    if (_codeCtrl.text.trim().isEmpty || _passwordCtrl.text.length < 4) {
      setState(() {
        _error = strings.t(
          'Enter activation code and a local password (min 4 chars)',
          'أدخل رمز التفعيل وكلمة مرور محلية (4 أحرف على الأقل)',
        );
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SupabaseSyncService.instance.activateDevice(
        activationCode: _codeCtrl.text.trim(),
        deviceName: _deviceNameCtrl.text.trim(),
        ownerUsername: _usernameCtrl.text.trim(),
        ownerPassword: _passwordCtrl.text,
      );
      final ok = await ref.read(authProvider.notifier).loginOffline(
            _usernameCtrl.text.trim(),
            _passwordCtrl.text,
          );
      if (!mounted) return;
      if (ok) {
        context.go('/dashboard');
      } else {
        context.go('/login');
      }
    } catch (e) {
      if (!mounted) return;
      final raw = SupabaseSyncService.instance.extractError(e);
      final isNetErr = raw.toLowerCase().contains('failed host lookup') ||
          raw.toLowerCase().contains('connection errored') ||
          raw.toLowerCase().contains('connection timeout') ||
          raw.toLowerCase().contains('socketexception');
      setState(() {
        _busy = false;
        _error = isNetErr
            ? strings.t(
                'No internet connection. Please connect to Wi-Fi or mobile data to activate this device and download your license.',
                'لا يوجد اتصال بالإنترنت. يرجى تفعيل Wi-Fi أو بيانات الهاتف لتفعيل الجهاز وتنزيل الترخيص لأول مرة.',
              )
            : raw;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final deviceUid = SignedLicenseService.instance.getOrCreateDeviceUid();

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
                  const Center(
                    child: TamwinatakBrandMark(size: 48, showWordmark: true, showTagline: true),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    strings.t('Device Activation (Offline License)', 'تفعيل الجهاز (الترخيص المحلي)'),
                    style: ErpTypography.h2(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.t(
                      'Enter your one-time activation code to bind this device and download your signed offline license.',
                      'أدخل رمز التفعيل لمرة واحدة لربط هذا الجهاز وتنزيل الترخيص الموقع للعمل بدون إنترنت.',
                    ),
                    style: ErpTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  ErpTextField(
                    label: strings.t('Activation Code *', 'رمز التفعيل *'),
                    hintText: 'TMW-XXXX-XXXX-XXXX',
                    controller: _codeCtrl,
                  ),
                  const SizedBox(height: 10),
                  ErpTextField(
                    label: strings.t('Device Name', 'اسم الجهاز'),
                    controller: _deviceNameCtrl,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ErpTextField(
                          label: strings.t('Local Username', 'اسم المستخدم المحلي'),
                          controller: _usernameCtrl,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ErpTextField(
                          label: strings.t('Local Password *', 'كلمة المرور المحلية *'),
                          controller: _passwordCtrl,
                          obscureText: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${strings.t('Device ID', 'معرف الجهاز')}: $deviceUid',
                    style: ErpTypography.micro(context),
                    textAlign: TextAlign.center,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: ErpTypography.caption(context).copyWith(color: ErpColors.danger),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 16),
                  ErpButton(
                    label: strings.t('Activate & Download License', 'تفعيل وتنزيل الترخيص'),
                    icon: Icons.verified_user_outlined,
                    isLoading: _busy,
                    onPressed: _activate,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            await ref.read(authProvider.notifier).logout();
                            if (context.mounted) context.go('/login');
                          },
                    child: Text(strings.t('Back to Login', 'العودة لتسجيل الدخول')),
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
