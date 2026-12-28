import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'ai_file_helper.dart';

class IoAiFileHelper implements AiFileHelper {
  @override
  Future<String> getModelsDirectoryPath() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'ai_models'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<int> length(String path) async {
    final f = File(path);
    return await f.exists() ? f.length() : 0;
  }

  @override
  Future<void> deleteIfExists(String path) async {
    final f = File(path);
    if (await f.exists()) {
      await f.delete();
    }
  }

  @override
  Future<void> rename(String from, String to) async {
    await deleteIfExists(to);
    await File(from).rename(to);
  }

  @override
  Future<void> appendStreamToFile({
    required Stream<List<int>> stream,
    required String filePath,
    required bool append,
    required void Function(int deltaBytes) onBytes,
    required bool Function() isCancelled,
  }) async {
    final f = File(filePath);
    if (!await f.parent.exists()) {
      await f.parent.create(recursive: true);
    }
    final sink = f.openWrite(mode: append ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in stream) {
        if (isCancelled()) break;
        sink.add(chunk);
        onBytes(chunk.length);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }
}

AiFileHelper createPlatformAiFileHelper() => IoAiFileHelper();
