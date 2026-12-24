import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import '../design_system/design_system.dart';
import '../l10n/erp_strings.dart';

/// Opens a live WebRTC rear-camera barcode scanner dialog using the browser's
/// `getUserMedia` and `BarcodeDetector` APIs with a manual input fallback.
Future<String?> showPlatformBarcodeScanner(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _WebBarcodeCameraDialog(),
  );
}

class _WebBarcodeCameraDialog extends StatefulWidget {
  const _WebBarcodeCameraDialog();

  @override
  State<_WebBarcodeCameraDialog> createState() => _WebBarcodeCameraDialogState();
}

class _WebBarcodeCameraDialogState extends State<_WebBarcodeCameraDialog> {
  static int _viewSeq = 0;
  late final String _viewType;
  final _manualCtrl = TextEditingController();

  web.HTMLVideoElement? _video;
  web.MediaStream? _stream;
  Timer? _scanTimer;
  JSObject? _detector;
  bool _starting = true;
  bool _detecting = false;
  bool _detectorSupported = true;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _viewType = 'tamwinatak-cam-${_viewSeq++}';
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final video = web.document.createElement('video') as web.HTMLVideoElement;
      video.autoplay = true;
      video.muted = true;
      video.setAttribute('playsinline', 'true');
      video.style.width = '100%';
      video.style.height = '100%';
      video.style.objectFit = 'cover';
      _video = video;

      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => video);

      final constraints = <String, dynamic>{
        'video': {
          'facingMode': {'ideal': 'environment'},
        },
        'audio': false,
      }.jsify() as web.MediaStreamConstraints;

      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(constraints)
          .toDart;
      if (!mounted) {
        _stopStream(stream);
        return;
      }
      _stream = stream;
      video.srcObject = stream;
      await video.play().toDart;

      final ctor = globalContext.getProperty('BarcodeDetector'.toJS);
      if (ctor != null && !ctor.isUndefinedOrNull) {
        final formats = <String, dynamic>{
          'formats': [
            'ean_13',
            'ean_8',
            'upc_a',
            'upc_e',
            'code_128',
            'code_39',
            'code_93',
            'codabar',
            'itf',
            'qr_code',
          ],
        }.jsify();
        _detector = (ctor as JSFunction).callAsConstructor<JSObject>(formats);
        _scanTimer = Timer.periodic(
          const Duration(milliseconds: 280),
          (_) => _scanFrame(),
        );
      } else {
        _detectorSupported = false;
      }

      if (mounted) setState(() => _starting = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _errorMsg = e.toString();
        });
      }
    }
  }

  Future<void> _scanFrame() async {
    if (_detecting || _detector == null || _video == null || !mounted) return;
    if (_video!.readyState < 2) return;
    _detecting = true;
    try {
      final promise = _detector!.callMethod<JSPromise<JSArray<JSObject>>>(
        'detect'.toJS,
        _video!,
      );
      final results = (await promise.toDart).toDart;
      if (results.isNotEmpty && mounted) {
        final raw = results.first.getProperty('rawValue'.toJS);
        final code = raw?.dartify()?.toString().trim() ?? '';
        if (code.isNotEmpty) {
          _cleanupCamera();
          if (mounted) Navigator.of(context).pop(code);
        }
      }
    } catch (_) {
      // Ignore single-frame decode failures
    } finally {
      _detecting = false;
    }
  }

  void _stopStream(web.MediaStream? stream) {
    if (stream == null) return;
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  void _cleanupCamera() {
    _scanTimer?.cancel();
    _scanTimer = null;
    _stopStream(_stream);
    _stream = null;
  }

  @override
  void dispose() {
    _cleanupCamera();
    _manualCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final primary = ErpColors.primaryOf(context);

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ErpRadius.cardOf(context)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(ErpSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.camera_alt_outlined, color: primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      strings.t('Camera Barcode Scanner', 'مسح الباركود بالكاميرا'),
                      style: ErpTypography.h2(context),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: ErpSpacing.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(ErpRadius.md),
                child: Container(
                  height: 250,
                  color: Colors.black,
                  child: _errorMsg != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              strings.t(
                                'Unable to access camera (check browser permissions or HTTPS). You can enter the barcode below.',
                                'تعذر فتح الكاميرا (تحقق من صلاحية الكاميرا في المتصفح). يمكنك كتابة الباركود أدناه.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            ),
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            HtmlElementView(viewType: _viewType),
                            if (_starting)
                              const Center(child: CircularProgressIndicator()),
                            Center(
                              child: Container(
                                width: 220,
                                height: 110,
                                decoration: BoxDecoration(
                                  border: Border.all(color: primary, width: 2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              if (!_detectorSupported && _errorMsg == null) ...[
                const SizedBox(height: 8),
                Text(
                  strings.t(
                    'Auto barcode detection is not supported in this browser; enter code manually below.',
                    'التعرف التلقائي غير مدعوم في هذا المتصفح؛ يمكنك إدخال الرقم يدوياً أدناه.',
                  ),
                  style: ErpTypography.caption(context),
                ),
              ],
              const SizedBox(height: ErpSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: ErpTextField(
                      controller: _manualCtrl,
                      hintText: strings.t('Or type barcode...', 'أو أدخل الباركود يدوياً...'),
                      prefixIcon: Icons.qr_code_scanner,
                      onSubmitted: (v) {
                        if (v.trim().isNotEmpty) Navigator.of(context).pop(v.trim());
                      },
                    ),
                  ),
                  const SizedBox(width: ErpSpacing.xs),
                  ErpButton(
                    label: strings.t('Use', 'اعتماد'),
                    onPressed: () {
                      final v = _manualCtrl.text.trim();
                      if (v.isNotEmpty) Navigator.of(context).pop(v);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
