import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Opens a background-isolate SQLite database connection on Windows, Android, and iOS.
QueryExecutor openConnection() {
  // Defer path resolution until Drift executes its first database query
  return LazyDatabase(() async {
    // Locate platform-specific writable application documents folder
    final dir = await getApplicationDocumentsDirectory();
    // Build path to the local grocery_erp.sqlite database file
    final file = File(p.join(dir.path, 'grocery_erp.sqlite'));
    // Run SQLite queries in a dedicated background isolate to keep POS UI at 60fps
    return NativeDatabase.createInBackground(
      file,
      setup: (db) {
        db.execute('PRAGMA journal_mode = WAL;');
        db.execute('PRAGMA synchronous = NORMAL;');
        db.execute('PRAGMA temp_store = MEMORY;');
        db.execute('PRAGMA cache_size = -8000;');
      },
    );
  });
}
