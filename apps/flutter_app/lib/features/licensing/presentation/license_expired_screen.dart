import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/l10n/erp_strings.dart';
import '../../../core/licensing/signed_license_service.dart';
import '../../../core/sync/supabase_sync_service.dart';
import '../../auth/presentation/auth_provider.dart';

class LicenseExpiredScreen extends ConsumerStatefulWidget {
  const LicenseExpiredScreen({super.key});

  @override
  ConsumerState<LicenseExpiredScreen> createState() => _LicenseExpiredScreenState();
}

class _LicenseExpiredScreenState extends ConsumerState<LicenseExpiredScreen> {
  final _monthsCtrl = TextEditingController(text: '1');
  final _refCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _method = 'BANK_TRANSFER';
  bool _submitting = false;
  String? _message;

  @override
  void dispose() {
    _monthsCtrl.dispose();
    _refCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitRenewal(ErpStrings strings) async {
    setState(() {
      _submitting = true;
      _message = null;
    });
    try {
      await SupabaseSyncService.instance.submitRenewalRequest(
        months: int.tryParse(_monthsCtrl.text.trim()) ?? 1,
        paymentMethod: _method,
        referenceNo: _refCtrl.text.trim(),
        amount: double.tryParse(_amountCtrl.text.trim()) ?? 0,
        notes: _notesCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _message = strings.t(
          'Renewal request submitted! Once the administrator confirms payment, re-activate or sync to restore offline access.',
          'تم إرسال طلب التجديد بنجاح! بعد تأكيد الدفع من الإدارة قم بالمزامنة أو التفعيل لاستعادة العمل.',
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _message = SupabaseSyncService.instance.extractError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final lic = SignedLicenseService.instance.loadLicense();

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ErpCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.timer_off_rounded, size: 48, color: ErpColors.danger),
                  const SizedBox(height: 12),
                  Text(
                    strings.t('Offline Subscription Expired', 'انتهت صلاحية الاشتراك المحلي'),
                    style: ErpTypography.h2(context),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.t(
                      'Your local business data (invoices, customers, and inventory) is safely preserved. Submit a renewal request below or enter a new activation code.',
                      'جميع بياناتك المحلية (الفواتير والعملاء والمخزون) محفوظة بأمان. أرسل طلب تجديد أدناه أو أدخل رمز تفعيل جديد.',
                    ),
                    style: ErpTypography.caption(context),
                    textAlign: TextAlign.center,
                  ),
                  if (lic?.expiresAt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${strings.t('Expired At', 'تاريخ الانتهاء')}: ${lic!.expiresAt!.toLocal()}',
                      style: ErpTypography.micro(context),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ErpTextField(
                          label: strings.t('Months', 'الأشهر'),
                          controller: _monthsCtrl,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _method,
                          decoration: InputDecoration(labelText: strings.t('Payment Method', 'طريقة الدفع')),
                          items: [
                            DropdownMenuItem(value: 'BANK_TRANSFER', child: Text(strings.t('Bank Transfer', 'تحويل بنكي'))),
                            DropdownMenuItem(value: 'CASH', child: Text(strings.t('Cash', 'نقدي'))),
                            DropdownMenuItem(value: 'WALLET', child: Text(strings.t('Wallet', 'محفظة'))),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _method = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ErpTextField(
                          label: strings.t('Amount Paid', 'المبلغ'),
                          controller: _amountCtrl,
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ErpTextField(
                          label: strings.t('Reference No.', 'رقم المرجع'),
                          controller: _refCtrl,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ErpTextField(label: strings.t('Notes', 'ملاحظات'), controller: _notesCtrl),
                  if (_message != null) ...[
                    const SizedBox(height: 10),
                    Text(_message!, style: ErpTypography.caption(context), textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 14),
                  ErpButton(
                    label: strings.t('Submit Online Renewal Request', 'إرسال طلب تجديد أونلاين'),
                    icon: Icons.send_rounded,
                    isLoading: _submitting,
                    onPressed: () => _submitRenewal(strings),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(
                        onPressed: () => context.go('/activate'),
                        child: Text(strings.t('Enter Activation Code', 'إدخال رمز تفعيل')),
                      ),
                      TextButton(
                        onPressed: () async {
                          await ref.read(authProvider.notifier).logout();
                          if (context.mounted) context.go('/login');
                        },
                        child: Text(strings.t('Back to Login', 'تسجيل الدخول')),
                      ),
                    ],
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
