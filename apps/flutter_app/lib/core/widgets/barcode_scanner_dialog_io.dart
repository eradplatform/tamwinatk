import 'dart:io';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';

/// Native (Android / iOS / Desktop) barcode scanner dialog.
/// On Android/iOS it requests runtime camera permission and opens MobileScanner
/// with flashlight, camera switch, lifecycle handling, and manual fallback.
Future<String?> showPlatformBarcodeScanner(BuildContext context) async {
  return showErpDialog<String>(
    context: context,
    title: ErpStrings.of(context).t('Scan Barcode with Camera', 'مسح الباركود بالكاميرا'),
    maxWidth: 440,
    builder: (ctx) => _NativeBarcodeScannerBody(
      onDetected: (code) => Navigator.of(ctx).pop(code),
      onCancel: () => Navigator.of(ctx).pop(),
    ),
  );
}

class _NativeBarcodeScannerBody extends StatefulWidget {
  final ValueChanged<String> onDetected;
  final VoidCallback onCancel;

  const _NativeBarcodeScannerBody({
    required this.onDetected,
    required this.onCancel,
  });

  @override
  State<_NativeBarcodeScannerBody> createState() => _NativeBarcodeScannerBodyState();
}

class _NativeBarcodeScannerBodyState extends State<_NativeBarcodeScannerBody>
    with WidgetsBindingObserver {
  final TextEditingController _manualCtrl = TextEditingController();
  MobileScannerController? _scannerController;

  bool get _supportsMobileCamera => Platform.isAndroid || Platform.isIOS;

  bool _checkingPermission = true;
  bool _permissionGranted = false;
  bool _permanentlyDenied = false;
  bool _torchOn = false;
  bool _hasScanned = false;
  String? _cameraError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_supportsMobileCamera) {
      _requestCameraPermission();
    } else {
      _checkingPermission = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _scannerController;
    if (controller == null || !_permissionGranted) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      controller.stop();
    } else if (state == AppLifecycleState.resumed) {
      controller.start();
    }
  }

  Future<void> _requestCameraPermission() async {
    setState(() {
      _checkingPermission = true;
      _cameraError = null;
    });
    try {
      var status = await Permission.camera.status;
      if (!status.isGranted) {
        status = await Permission.camera.request();
      }
      if (!mounted) return;
      if (status.isGranted) {
        _scannerController ??= MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
          facing: CameraFacing.back,
        );
        setState(() {
          _permissionGranted = true;
          _permanentlyDenied = false;
          _checkingPermission = false;
        });
      } else {
        setState(() {
          _permissionGranted = false;
          _permanentlyDenied = status.isPermanentlyDenied;
          _checkingPermission = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checkingPermission = false;
        _permissionGranted = false;
        _cameraError = e.toString();
      });
    }
  }

  void _handleBarcodeCapture(BarcodeCapture capture) {
    if (_hasScanned) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _hasScanned = true;
        widget.onDetected(raw);
        return;
      }
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _scannerController;
    if (controller == null) return;
    try {
      await controller.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scannerController?.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_supportsMobileCamera) ...[
          if (_checkingPermission)
            const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_permissionGranted && _scannerController != null && _cameraError == null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(ErpRadius.md),
              child: SizedBox(
                height: 240,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _scannerController!,
                      onDetect: _handleBarcodeCapture,
                      errorBuilder: (ctx, error, child) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(ErpSpacing.md),
                            child: Text(
                              strings.t(
                                'Camera unavailable (${error.errorCode.name}). Enter barcode below.',
                                'الكاميرا غير متاحة (${error.errorCode.name}). أدخل الباركود يدوياً أدناه.',
                              ),
                              textAlign: TextAlign.center,
                              style: ErpTypography.caption(ctx),
                            ),
                          ),
                        );
                      },
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton.filledTonal(
                            tooltip: strings.t('Flashlight', 'الفلاش'),
                            onPressed: _toggleTorch,
                            icon: Icon(_torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filledTonal(
                            tooltip: strings.t('Switch Camera', 'تبديل الكاميرا'),
                            onPressed: () => _scannerController?.switchCamera(),
                            icon: const Icon(Icons.cameraswitch_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: ErpSpacing.sm),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(ErpSpacing.md),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(ErpRadius.md),
              ),
              child: Column(
                children: [
                  const Icon(Icons.no_photography_outlined, size: 36),
                  const SizedBox(height: ErpSpacing.xs),
                  Text(
                    _cameraError != null
                        ? strings.t(
                            'Unable to initialize camera. You can enter the barcode manually.',
                            'تعذر تشغيل الكاميرا. يمكنك إدخال الباركود يدوياً.',
                          )
                        : _permanentlyDenied
                            ? strings.t(
                                'Camera permission is permanently denied. Open App Settings to enable it.',
                                'تم رفض إذن الكاميرا بشكل دائم. افتح إعدادات التطبيق لتفعيله.',
                              )
                            : strings.t(
                                'Camera permission is required to scan barcodes.',
                                'يلزم منح إذن الكاميرا لمسح الباركود.',
                              ),
                    textAlign: TextAlign.center,
                    style: ErpTypography.caption(context),
                  ),
                  const SizedBox(height: ErpSpacing.sm),
                  if (_permanentlyDenied)
                    ErpButton(
                      label: strings.t('Open Settings', 'فتح الإعدادات'),
                      icon: Icons.settings_outlined,
                      onPressed: openAppSettings,
                    )
                  else
                    ErpButton(
                      label: strings.t('Grant Camera Permission', 'منح إذن الكاميرا'),
                      icon: Icons.camera_alt_outlined,
                      onPressed: _requestCameraPermission,
                    ),
                ],
              ),
            ),
            const SizedBox(height: ErpSpacing.sm),
          ],
        ] else ...[
          Text(
            strings.t(
              'Use a USB/Bluetooth barcode scanner or enter the barcode below:',
              'استخدم قارئ الباركود أو أدخل رقم الباركود يدوياً أدناه:',
            ),
            style: ErpTypography.caption(context),
          ),
          const SizedBox(height: ErpSpacing.sm),
        ],
        ErpTextField(
          label: strings.t('Manual Barcode', 'إدخال الباركود يدوياً'),
          controller: _manualCtrl,
          autofocus: !_supportsMobileCamera,
          prefixIcon: Icons.qr_code_scanner_rounded,
          onSubmitted: (v) {
            final trimmed = v.trim();
            if (trimmed.isNotEmpty && !_hasScanned) {
              _hasScanned = true;
              widget.onDetected(trimmed);
            }
          },
        ),
        const SizedBox(height: ErpSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            ErpButton(
              label: strings.t('Cancel', 'إلغاء'),
              variant: ErpButtonVariant.secondary,
              onPressed: widget.onCancel,
            ),
            const SizedBox(width: ErpSpacing.xs),
            ErpButton(
              label: strings.t('Confirm', 'تأكيد'),
              onPressed: () {
                final v = _manualCtrl.text.trim();
                if (v.isEmpty) {
                  widget.onCancel();
                } else if (!_hasScanned) {
                  _hasScanned = true;
                  widget.onDetected(v);
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}
