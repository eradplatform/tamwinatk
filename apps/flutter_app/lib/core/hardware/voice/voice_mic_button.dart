import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../design_system/erp_tokens.dart';

/// Shared speech-to-text controller ensuring only one input listens at a time.
class _VoiceInputCoordinator {
  _VoiceInputCoordinator._();
  static final _VoiceInputCoordinator instance = _VoiceInputCoordinator._();

  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;
  VoidCallback? _activeStopCallback;

  Future<bool> ensureInitialized({
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  }) async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize(
        onStatus: onStatus,
        onError: (err) => onError(err.errorMsg),
      );
      return _initialized;
    } catch (_) {
      return false;
    }
  }

  Future<void> startListening({
    required VoidCallback onStopPrevious,
    required String localeId,
    required void Function(String words, bool finalResult) onResult,
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  }) async {
    if (_activeStopCallback != null && _activeStopCallback != onStopPrevious) {
      _activeStopCallback!.call();
    }
    _activeStopCallback = onStopPrevious;
    if (_speech.isListening) {
      await _speech.stop();
    }
    final ok = await ensureInitialized(onStatus: onStatus, onError: onError);
    if (!ok) {
      onError('Speech recognition unavailable');
      return;
    }
    bool retriedOnline = false;
    Future<void> listenWithMode({required bool onDevice}) async {
      try {
        await _speech.listen(
          listenOptions: SpeechListenOptions(
            partialResults: true,
            cancelOnError: true,
            onDevice: onDevice,
            localeId: localeId,
          ),
          onResult: (res) => onResult(res.recognizedWords, res.finalResult),
        );
      } catch (e) {
        if (onDevice && !retriedOnline) {
          retriedOnline = true;
          await listenWithMode(onDevice: false);
        } else {
          onError(e.toString());
        }
      }
    }

    await listenWithMode(onDevice: !kIsWeb);
  }

  Future<void> stopListening(VoidCallback ownerCallback) async {
    if (_activeStopCallback == ownerCallback) {
      _activeStopCallback = null;
    }
    if (_speech.isListening) {
      await _speech.stop();
    }
  }
}

/// Combines an optional existing [suffixIcon] with a compact [VoiceMicButton].
Widget mergeSuffixWithMic({
  Widget? existingSuffix,
  required Widget micButton,
}) {
  if (existingSuffix == null) return micButton;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [existingSuffix, micButton],
  );
}

/// Microphone button that dictates speech directly into a [TextEditingController]
/// (and/or notifies [onTextRecognized]) using the active app locale.
class VoiceMicButton extends StatefulWidget {
  final TextEditingController? controller;
  final ValueChanged<String>? onTextRecognized;
  final bool enabled;
  final double iconSize;

  const VoiceMicButton({
    super.key,
    this.controller,
    this.onTextRecognized,
    this.enabled = true,
    this.iconSize = 18,
  });

  @override
  State<VoiceMicButton> createState() => _VoiceMicButtonState();
}

class _VoiceMicButtonState extends State<VoiceMicButton> {
  bool _listening = false;
  String _prefixBeforeDictation = '';

  void _forceStopState() {
    if (mounted && _listening) {
      setState(() => _listening = false);
    }
  }

  Future<void> _toggle() async {
    if (!widget.enabled) return;
    final coordinator = _VoiceInputCoordinator.instance;
    if (_listening) {
      await coordinator.stopListening(_forceStopState);
      if (mounted) setState(() => _listening = false);
      return;
    }

    final existing = widget.controller?.text ?? '';
    _prefixBeforeDictation = existing.trim().isEmpty ? '' : '${existing.trimRight()} ';
    final lang = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ar';
    final localeId = lang == 'ar' ? 'ar-SA' : 'en-US';

    setState(() => _listening = true);
    await coordinator.startListening(
      onStopPrevious: _forceStopState,
      localeId: localeId,
      onResult: (words, isFinal) {
        if (!mounted) return;
        final combined = '$_prefixBeforeDictation$words';
        if (widget.controller != null) {
          widget.controller!.value = TextEditingValue(
            text: combined,
            selection: TextSelection.collapsed(offset: combined.length),
          );
        }
        widget.onTextRecognized?.call(combined);
        if (isFinal && mounted) {
          setState(() => _listening = false);
        }
      },
      onStatus: (status) {
        if (!mounted) return;
        if (status == 'done' || status == 'notListening') {
          setState(() => _listening = false);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() => _listening = false);
        final isAr = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
        final lower = err.toLowerCase();
        final isNetOrLang = lower.contains('network') ||
            lower.contains('language') ||
            lower.contains('not_available') ||
            lower.contains('error_client') ||
            lower.contains('error_audio');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(
              isNetOrLang
                  ? (isAr
                      ? 'لتشغيل الإدخال الصوتي أوفلاين: حمّل حزمة اللغة العربية/الإنجليزية من إعدادات الهاتف ← التعرف على الكلام على الجهاز'
                      : 'For offline voice input, download the offline Arabic/English speech pack in Phone Settings → On-device speech recognition.')
                  : (isAr
                      ? 'تعذر تشغيل الإدخال الصوتي على هذا الجهاز'
                      : 'Voice input unavailable: $err'),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    if (_listening) {
      _VoiceInputCoordinator.instance.stopListening(_forceStopState);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.maybeLocaleOf(context)?.languageCode == 'ar';
    return IconButton(
      tooltip: _listening
          ? (isAr ? 'إيقاف الإملاء الصوتي' : 'Stop voice input')
          : (isAr ? 'إدخال بالصوت' : 'Voice input'),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(
        _listening ? Icons.mic : Icons.mic_none_outlined,
        size: widget.iconSize,
        color: _listening ? ErpColors.danger : ErpColors.textMuted(context),
      ),
      onPressed: widget.enabled ? _toggle : null,
    );
  }
}
