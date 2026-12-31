import 'dart:async';
import 'dart:io';
import 'package:llama_flutter_android/llama_flutter_android.dart';
import 'ai_runtime_engine.dart';

class AndroidLlamaRuntimeEngine implements AiRuntimeEngine {
  LlamaController? _controller;

  LlamaController _ensureController() => _controller ??= LlamaController();

  @override
  bool get isSupportedOnPlatform => Platform.isAndroid || Platform.isIOS;

  @override
  Future<bool> isModelLoaded() async {
    if (!isSupportedOnPlatform || _controller == null) return false;
    try {
      return await _controller!.isModelLoaded();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> loadModel({
    required String modelPath,
    int threads = 4,
    int contextSize = 2048,
    int? gpuLayers,
  }) async {
    if (!isSupportedOnPlatform) {
      throw UnsupportedError('Local GGUF inference is only supported on Android and iOS');
    }
    final ctrl = _ensureController();
    final already = await ctrl.isModelLoaded();
    if (already) {
      await ctrl.dispose();
      _controller = LlamaController();
    }
    await _ensureController().loadModel(
      modelPath: modelPath,
      threads: threads,
      contextSize: contextSize,
      gpuLayers: gpuLayers,
    );
  }

  @override
  Stream<String> generateChat({
    required List<AiRuntimeChatMessage> messages,
    int maxTokens = 512,
    double temperature = 0.4,
  }) {
    final ctrl = _controller;
    if (ctrl == null) {
      return const Stream.empty();
    }
    return ctrl.generateChat(
      messages: messages
          .map((m) => ChatMessage(role: m.role, content: m.content))
          .toList(),
      maxTokens: maxTokens,
      temperature: temperature,
    );
  }

  @override
  Future<void> stop() async {
    if (_controller != null) {
      await _controller!.stop();
    }
  }

  @override
  Future<void> dispose() async {
    if (_controller != null) {
      await _controller!.dispose();
      _controller = null;
    }
  }

  @override
  Future<DeviceMemoryInfo> getDeviceMemoryInfo() async {
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        final f = File('/proc/meminfo');
        if (await f.exists()) {
          final lines = await f.readAsLines();
          int totalKb = 0;
          int availKb = 0;
          for (final line in lines) {
            if (line.startsWith('MemTotal:')) {
              totalKb = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
            } else if (line.startsWith('MemAvailable:')) {
              availKb = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
            }
          }
          if (totalKb > 0) {
            return DeviceMemoryInfo(
              totalRamMb: totalKb ~/ 1024,
              availableRamMb: (availKb > 0 ? availKb : totalKb ~/ 2) ~/ 1024,
            );
          }
        }
      }
    } catch (_) {}
    return const DeviceMemoryInfo(totalRamMb: 4096, availableRamMb: 2048);
  }

  @override
  Future<bool> verifyGgufMagicHeader(String filePath) async {
    try {
      final f = File(filePath);
      if (!await f.exists()) return false;
      final len = await f.length();
      if (len < 1024 * 1024) return false; // Must be >= 1 MB
      final raf = await f.open();
      try {
        final header = await raf.read(4);
        // "GGUF" magic bytes: 0x47, 0x47, 0x55, 0x46
        return header.length == 4 &&
            header[0] == 0x47 &&
            header[1] == 0x47 &&
            header[2] == 0x55 &&
            header[3] == 0x46;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }
}

AiRuntimeEngine createPlatformAiRuntimeEngine() => AndroidLlamaRuntimeEngine();
