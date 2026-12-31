import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/storage/local_kv_storage.dart';
import 'ai_file_helper.dart';
import 'ai_runtime_engine.dart';

enum AiModelStatus {
  notDownloaded,
  downloadAvailable,
  downloading,
  paused,
  downloadFailed,
  downloadCompleted,
  loading,
  ready,
  insufficientMemory,
  modelCorrupted,
}

class AiModelSpec {
  final String id;
  final String name;
  final String nameAr;
  final String descriptionAr;
  final String downloadUrl;
  final int expectedSizeBytes;
  final int minTotalRamMb;
  final int requiredAvailableRamMb;
  final String quantization;
  final String arabicQuality;
  final bool isRecommendedDefault;

  const AiModelSpec({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.descriptionAr,
    required this.downloadUrl,
    required this.expectedSizeBytes,
    required this.minTotalRamMb,
    required this.requiredAvailableRamMb,
    required this.quantization,
    required this.arabicQuality,
    this.isRecommendedDefault = false,
  });

  double get sizeMb => expectedSizeBytes / (1024 * 1024);
}

const List<AiModelSpec> kSupportedLocalAiModels = [
  AiModelSpec(
    id: 'qwen2.5-0.5b-instruct-q4_k_m',
    name: 'Qwen 2.5 0.5B Instruct (Q4_K_M)',
    nameAr: 'Qwen 2.5 (0.5B) — خفيف وسريع',
    descriptionAr:
        'أصغر نموذج متعدد اللغات يدعم العربية والإنجليزية ونداء الأدوات. مثالي للأجهزة المتوسطة (~491 MB).',
    downloadUrl:
        'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf',
    expectedSizeBytes: 491000000,
    minTotalRamMb: 2048,
    requiredAvailableRamMb: 650,
    quantization: 'Q4_K_M',
    arabicQuality: 'جيد للأوامر البسيطة',
    isRecommendedDefault: true,
  ),
  AiModelSpec(
    id: 'qwen2.5-1.5b-instruct-q4_k_m',
    name: 'Qwen 2.5 1.5B Instruct (Q4_K_M)',
    nameAr: 'Qwen 2.5 (1.5B) — دقة عالية للعربية',
    descriptionAr:
        'دقة أعلى بكثير في فهم العربية واستخراج معاملات الأدوات المعقدة. يتطلب رام 4GB+ (~986 MB).',
    downloadUrl:
        'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
    expectedSizeBytes: 986000000,
    minTotalRamMb: 3500,
    requiredAvailableRamMb: 1200,
    quantization: 'Q4_K_M',
    arabicQuality: 'ممتاز للعربية والأدوات',
  ),
  AiModelSpec(
    id: 'llama-3.2-1b-instruct-q4_k_m',
    name: 'Llama 3.2 1B Instruct (Q4_K_M)',
    nameAr: 'Llama 3.2 (1B) — ممتاز للإنجليزية',
    descriptionAr:
        'نموذج Meta المدمج؛ سريع جداً في الإنجليزية ونداء الأدوات (~808 MB).',
    downloadUrl:
        'https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf',
    expectedSizeBytes: 808000000,
    minTotalRamMb: 2800,
    requiredAvailableRamMb: 950,
    quantization: 'Q4_K_M',
    arabicQuality: 'متوسط (أقوى بالإنجليزية)',
  ),
];

class AiModelManagerState {
  final String selectedModelId;
  final AiModelStatus status;
  final bool aiDisabled;
  final int downloadedBytes;
  final int totalBytes;
  final String? errorMessage;
  final String? localFilePath;
  final DeviceMemoryInfo? memoryInfo;
  final int? lastLoadMs;
  final double? lastTokensPerSec;

  const AiModelManagerState({
    required this.selectedModelId,
    required this.status,
    this.aiDisabled = false,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
    this.localFilePath,
    this.memoryInfo,
    this.lastLoadMs,
    this.lastTokensPerSec,
  });

  AiModelSpec get selectedModel => kSupportedLocalAiModels.firstWhere(
        (m) => m.id == selectedModelId,
        orElse: () => kSupportedLocalAiModels.first,
      );

  double get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  AiModelManagerState copyWith({
    String? selectedModelId,
    AiModelStatus? status,
    bool? aiDisabled,
    int? downloadedBytes,
    int? totalBytes,
    String? errorMessage,
    bool clearError = false,
    String? localFilePath,
    DeviceMemoryInfo? memoryInfo,
    int? lastLoadMs,
    double? lastTokensPerSec,
  }) {
    return AiModelManagerState(
      selectedModelId: selectedModelId ?? this.selectedModelId,
      status: status ?? this.status,
      aiDisabled: aiDisabled ?? this.aiDisabled,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      localFilePath: localFilePath ?? this.localFilePath,
      memoryInfo: memoryInfo ?? this.memoryInfo,
      lastLoadMs: lastLoadMs ?? this.lastLoadMs,
      lastTokensPerSec: lastTokensPerSec ?? this.lastTokensPerSec,
    );
  }
}

class AiModelManagerNotifier extends Notifier<AiModelManagerState> {
  static const _kSelectedModelKey = 'ai_selected_gguf_model_id';
  static const _kAiDisabledKey = 'ai_local_model_disabled';

  final AiRuntimeEngine _runtime = createAiRuntimeEngine();
  final AiFileHelper _files = createAiFileHelper();
  CancelToken? _cancelToken;
  bool _pauseRequested = false;
  bool _initialized = false;

  AiRuntimeEngine get runtime => _runtime;

  @override
  AiModelManagerState build() {
    final savedId = readLocalKv(_kSelectedModelKey) ??
        kSupportedLocalAiModels.first.id;
    final disabled = readLocalKv(_kAiDisabledKey) == 'true';
    return AiModelManagerState(
      selectedModelId: savedId,
      status: AiModelStatus.notDownloaded,
      aiDisabled: disabled,
    );
  }

  /// Lazy initialization — ONLY called when user opens AI screen / Model Manager.
  Future<void> initializeOnDemand() async {
    if (_initialized) return;
    _initialized = true;
    await refreshStatus();
  }

  Future<String> _ggufPath(String modelId) async {
    final dir = await _files.getModelsDirectoryPath();
    return '$dir/$modelId.gguf';
  }

  Future<String> _partPath(String modelId) async {
    final dir = await _files.getModelsDirectoryPath();
    return '$dir/$modelId.gguf.part';
  }

  Future<void> refreshStatus() async {
    final model = state.selectedModel;
    final mem = await _runtime.getDeviceMemoryInfo();
    if (kIsWeb || !_runtime.isSupportedOnPlatform) {
      state = state.copyWith(
        status: AiModelStatus.downloadAvailable,
        memoryInfo: mem,
        clearError: true,
      );
      return;
    }

    final gguf = await _ggufPath(model.id);
    final part = await _partPath(model.id);

    if (await _runtime.isModelLoaded()) {
      state = state.copyWith(
        status: AiModelStatus.ready,
        localFilePath: gguf,
        memoryInfo: mem,
        clearError: true,
      );
      return;
    }

    if (await _files.exists(gguf)) {
      final size = await _files.length(gguf);
      final minValidBytes = (model.expectedSizeBytes * 0.80).round();
      final validHeader = await _runtime.verifyGgufMagicHeader(gguf);
      if (!validHeader || size < minValidBytes) {
        state = state.copyWith(
          status: AiModelStatus.modelCorrupted,
          downloadedBytes: size,
          totalBytes: model.expectedSizeBytes,
          localFilePath: gguf,
          memoryInfo: mem,
          errorMessage: 'ملف النموذج تالف أو غير مكتمل. يرجى حذفه وإعادة التحميل.',
        );
        return;
      }
      state = state.copyWith(
        status: AiModelStatus.downloadCompleted,
        downloadedBytes: size,
        totalBytes: size,
        localFilePath: gguf,
        memoryInfo: mem,
        clearError: true,
      );
      return;
    }

    if (await _files.exists(part)) {
      final partial = await _files.length(part);
      state = state.copyWith(
        status: AiModelStatus.paused,
        downloadedBytes: partial,
        totalBytes: model.expectedSizeBytes,
        memoryInfo: mem,
        clearError: true,
      );
      return;
    }

    state = state.copyWith(
      status: AiModelStatus.downloadAvailable,
      downloadedBytes: 0,
      totalBytes: model.expectedSizeBytes,
      memoryInfo: mem,
      clearError: true,
    );
  }

  Future<void> selectModel(String modelId) async {
    if (state.status == AiModelStatus.downloading) return;
    await unloadModel();
    writeLocalKv(_kSelectedModelKey, modelId);
    state = state.copyWith(
      selectedModelId: modelId,
      status: AiModelStatus.notDownloaded,
      clearError: true,
    );
    await refreshStatus();
  }

  Future<void> setAiDisabled(bool disabled) async {
    writeLocalKv(_kAiDisabledKey, disabled ? 'true' : 'false');
    if (disabled) {
      await unloadModel();
    }
    state = state.copyWith(aiDisabled: disabled);
  }

  Future<void> startOrResumeDownload({Dio? customDio}) async {
    if (state.status == AiModelStatus.downloading) return;
    final model = state.selectedModel;
    if (kIsWeb || !_runtime.isSupportedOnPlatform) {
      state = state.copyWith(
        status: AiModelStatus.downloadFailed,
        errorMessage: 'تنزيل نموذج GGUF المحلي مدعوم على تطبيق Android فقط.',
      );
      return;
    }

    _pauseRequested = false;
    _cancelToken = CancelToken();
    final part = await _partPath(model.id);
    final gguf = await _ggufPath(model.id);
    int existingBytes = await _files.length(part);

    state = state.copyWith(
      status: AiModelStatus.downloading,
      downloadedBytes: existingBytes,
      totalBytes: model.expectedSizeBytes,
      clearError: true,
    );

    final dio = customDio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(minutes: 15),
            followRedirects: true,
          ),
        );

    try {
      final response = await dio.get<ResponseBody>(
        model.downloadUrl,
        cancelToken: _cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: existingBytes > 0 ? {'Range': 'bytes=$existingBytes-'} : null,
        ),
      );

      final statusCode = response.statusCode ?? 0;
      if (statusCode != 200 && statusCode != 206) {
        throw StateError('HTTP $statusCode while downloading model');
      }
      final contentType =
          (response.headers.value(Headers.contentTypeHeader) ?? '').toLowerCase();
      if (contentType.contains('text/html') || contentType.contains('application/json')) {
        throw StateError('Invalid model response ($contentType)');
      }

      final isResumed = statusCode == 206 && existingBytes > 0;
      if (!isResumed) {
        existingBytes = 0;
      }

      final contentLen = int.tryParse(
            response.headers.value(Headers.contentLengthHeader) ?? '',
          ) ??
          0;
      final total = isResumed && contentLen > 0
          ? existingBytes + contentLen
          : (contentLen > 0 ? contentLen : model.expectedSizeBytes);

      int current = existingBytes;
      state = state.copyWith(downloadedBytes: current, totalBytes: total);
      var lastUiEmit = DateTime.fromMillisecondsSinceEpoch(0);

      await _files.appendStreamToFile(
        stream: response.data!.stream,
        filePath: part,
        append: isResumed,
        onBytes: (delta) {
          current += delta;
          final now = DateTime.now();
          if (now.difference(lastUiEmit).inMilliseconds >= 200 || current >= total) {
            lastUiEmit = now;
            state = state.copyWith(downloadedBytes: current, totalBytes: total);
          }
        },
        isCancelled: () => _cancelToken?.isCancelled == true,
      );

      if (_pauseRequested) {
        state = state.copyWith(status: AiModelStatus.paused, downloadedBytes: current, totalBytes: total);
        return;
      }
      if (_cancelToken?.isCancelled == true) {
        await _files.deleteIfExists(part);
        state = state.copyWith(
          status: AiModelStatus.downloadAvailable,
          downloadedBytes: 0,
        );
        return;
      }

      final finalPartLen = await _files.length(part);
      final minAcceptable =
          contentLen > 0 ? (total * 0.98).round() : (model.expectedSizeBytes * 0.80).round();
      if (finalPartLen < minAcceptable) {
        state = state.copyWith(
          status: AiModelStatus.paused,
          downloadedBytes: finalPartLen,
          totalBytes: total,
          errorMessage: 'انقطع التنزيل قبل الاكتمال. اضغط استئناف التنزيل لإكماله.',
        );
        return;
      }

      await _files.rename(part, gguf);
      final valid = await _runtime.verifyGgufMagicHeader(gguf);
      if (!valid) {
        state = state.copyWith(
          status: AiModelStatus.modelCorrupted,
          localFilePath: gguf,
          errorMessage: 'فشل التحقق من سلامة ملف GGUF بعد التنزيل.',
        );
        return;
      }

      state = state.copyWith(
        status: AiModelStatus.downloadCompleted,
        downloadedBytes: finalPartLen,
        totalBytes: finalPartLen,
        localFilePath: gguf,
        clearError: true,
      );
    } on DioException catch (e) {
      if (_pauseRequested) {
        state = state.copyWith(status: AiModelStatus.paused);
      } else if (CancelToken.isCancel(e)) {
        await _files.deleteIfExists(part);
        state = state.copyWith(
          status: AiModelStatus.downloadAvailable,
          downloadedBytes: 0,
        );
      } else {
        state = state.copyWith(
          status: AiModelStatus.downloadFailed,
          errorMessage: 'فشل التنزيل: ${e.message ?? e.type.name}',
        );
      }
    } catch (e) {
      state = state.copyWith(
        status: AiModelStatus.downloadFailed,
        errorMessage: 'خطأ أثناء التنزيل: $e',
      );
    }
  }

  void pauseDownload() {
    if (state.status != AiModelStatus.downloading) return;
    _pauseRequested = true;
    _cancelToken?.cancel('paused');
  }

  Future<void> cancelDownload() async {
    _pauseRequested = false;
    _cancelToken?.cancel('cancelled');
    final part = await _partPath(state.selectedModel.id);
    await _files.deleteIfExists(part);
    state = state.copyWith(
      status: AiModelStatus.downloadAvailable,
      downloadedBytes: 0,
      clearError: true,
    );
  }

  Future<void> loadDownloadedModel() async {
    if (state.aiDisabled || state.status == AiModelStatus.loading) return;
    final model = state.selectedModel;
    final mem = await _runtime.getDeviceMemoryInfo();
    final safeHeadroomMb = model.requiredAvailableRamMb + 150;
    if (mem.availableRamMb < safeHeadroomMb) {
      state = state.copyWith(
        status: AiModelStatus.insufficientMemory,
        memoryInfo: mem,
        errorMessage:
            'الذاكرة المتاحة (${mem.availableRamMb} MB) أقل من المطلوب الآمن لتشغيل النموذج ($safeHeadroomMb MB).',
      );
      return;
    }

    final gguf = await _ggufPath(model.id);
    final fileBytes = await _files.length(gguf);
    final minValidBytes = (model.expectedSizeBytes * 0.80).round();
    if (!await _files.exists(gguf) ||
        fileBytes < minValidBytes ||
        !await _runtime.verifyGgufMagicHeader(gguf)) {
      state = state.copyWith(
        status: AiModelStatus.modelCorrupted,
        memoryInfo: mem,
        errorMessage: 'النموذج غير مكتمل أو تالف. يرجى حذفه وإعادة التنزيل.',
      );
      return;
    }

    state = state.copyWith(
      status: AiModelStatus.loading,
      memoryInfo: mem,
      clearError: true,
    );

    final sw = Stopwatch()..start();
    try {
      final ctxSize = mem.totalRamMb >= 6000 ? 1536 : 1024;
      final threads = mem.totalRamMb >= 6000 ? 4 : 2;
      await _runtime.loadModel(
        modelPath: gguf,
        threads: threads,
        contextSize: ctxSize,
        gpuLayers: 0,
      );
      sw.stop();
      state = state.copyWith(
        status: AiModelStatus.ready,
        localFilePath: gguf,
        lastLoadMs: sw.elapsedMilliseconds,
        clearError: true,
      );
    } catch (e) {
      sw.stop();
      state = state.copyWith(
        status: AiModelStatus.downloadCompleted,
        errorMessage: 'تعذر تحميل النموذج في الذاكرة: $e',
      );
    }
  }

  Future<void> unloadModel() async {
    await _runtime.dispose();
    if (state.status == AiModelStatus.ready) {
      state = state.copyWith(status: AiModelStatus.downloadCompleted);
    }
  }

  Future<void> deleteModel() async {
    await unloadModel();
    final id = state.selectedModel.id;
    await _files.deleteIfExists(await _ggufPath(id));
    await _files.deleteIfExists(await _partPath(id));
    state = state.copyWith(
      status: AiModelStatus.downloadAvailable,
      downloadedBytes: 0,
      totalBytes: state.selectedModel.expectedSizeBytes,
      clearError: true,
    );
  }

  void recordInferenceMetrics({required double tokensPerSec}) {
    state = state.copyWith(lastTokensPerSec: tokensPerSec);
  }
}

final aiModelManagerProvider =
    NotifierProvider<AiModelManagerNotifier, AiModelManagerState>(
  AiModelManagerNotifier.new,
);
