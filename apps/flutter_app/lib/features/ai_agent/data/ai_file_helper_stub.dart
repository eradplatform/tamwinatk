import 'ai_file_helper.dart';

class StubAiFileHelper implements AiFileHelper {
  @override
  Future<String> getModelsDirectoryPath() async => '/tmp/ai_models';
  @override
  Future<bool> exists(String path) async => false;
  @override
  Future<int> length(String path) async => 0;
  @override
  Future<void> deleteIfExists(String path) async {}
  @override
  Future<void> rename(String from, String to) async {}
  @override
  Future<void> appendStreamToFile({
    required Stream<List<int>> stream,
    required String filePath,
    required bool append,
    required void Function(int deltaBytes) onBytes,
    required bool Function() isCancelled,
  }) async {}
}

AiFileHelper createPlatformAiFileHelper() => StubAiFileHelper();
