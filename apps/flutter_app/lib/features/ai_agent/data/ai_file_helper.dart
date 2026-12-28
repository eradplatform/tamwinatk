import 'ai_file_helper_stub.dart'
    if (dart.library.io) 'ai_file_helper_io.dart';

abstract class AiFileHelper {
  Future<String> getModelsDirectoryPath();
  Future<bool> exists(String path);
  Future<int> length(String path);
  Future<void> deleteIfExists(String path);
  Future<void> rename(String from, String to);
  Future<void> appendStreamToFile({
    required Stream<List<int>> stream,
    required String filePath,
    required bool append,
    required void Function(int deltaBytes) onBytes,
    required bool Function() isCancelled,
  });
}

AiFileHelper createAiFileHelper() => createPlatformAiFileHelper();
