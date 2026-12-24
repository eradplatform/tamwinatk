import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

/// Opens an IndexedDB-backed SQLite Wasm database connection for Flutter Web builds.
QueryExecutor openConnection() {
  // Lazily initialize Wasm SQLite worker and IndexedDB persistence
  return DatabaseConnection.delayed(
    Future(() async {
      // Load sqlite3.wasm and drift_worker.js from the web root bundle
      final result = await WasmDatabase.open(
        databaseName: 'grocery_erp',
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: Uri.parse('drift_worker.js'),
      );
      // Return resolved Web QueryExecutor
      return result.resolvedExecutor;
    }),
  );
}
