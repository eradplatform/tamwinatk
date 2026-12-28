import 'ai_runtime_engine_stub.dart'
    if (dart.library.io) 'ai_runtime_engine_android.dart';

class AiRuntimeChatMessage {
  final String role; // 'system' | 'user' | 'assistant'
  final String content;
  const AiRuntimeChatMessage({required this.role, required this.content});
}

class DeviceMemoryInfo {
  final int totalRamMb;
  final int availableRamMb;
  const DeviceMemoryInfo({
    required this.totalRamMb,
    required this.availableRamMb,
  });
}

abstract class AiRuntimeEngine {
  bool get isSupportedOnPlatform;
  Future<bool> isModelLoaded();
  Future<void> loadModel({
    required String modelPath,
    int threads = 4,
    int contextSize = 2048,
    int? gpuLayers,
  });
  Stream<String> generateChat({
    required List<AiRuntimeChatMessage> messages,
    int maxTokens = 512,
    double temperature = 0.4,
  });
  Future<void> stop();
  Future<void> dispose();
  Future<DeviceMemoryInfo> getDeviceMemoryInfo();
  Future<bool> verifyGgufMagicHeader(String filePath);
}

AiRuntimeEngine createAiRuntimeEngine() => createPlatformAiRuntimeEngine();
