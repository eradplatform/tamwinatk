import 'dart:async';
import 'ai_runtime_engine.dart';

class StubAiRuntimeEngine implements AiRuntimeEngine {
  @override
  bool get isSupportedOnPlatform => false;

  @override
  Future<bool> isModelLoaded() async => false;

  @override
  Future<void> loadModel({
    required String modelPath,
    int threads = 4,
    int contextSize = 2048,
    int? gpuLayers,
  }) async {
    throw UnsupportedError('Local GGUF inference is only supported on Android');
  }

  @override
  Stream<String> generateChat({
    required List<AiRuntimeChatMessage> messages,
    int maxTokens = 512,
    double temperature = 0.4,
  }) {
    return const Stream.empty();
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<DeviceMemoryInfo> getDeviceMemoryInfo() async =>
      const DeviceMemoryInfo(totalRamMb: 4096, availableRamMb: 2048);

  @override
  Future<bool> verifyGgufMagicHeader(String filePath) async => false;
}

AiRuntimeEngine createPlatformAiRuntimeEngine() => StubAiRuntimeEngine();
