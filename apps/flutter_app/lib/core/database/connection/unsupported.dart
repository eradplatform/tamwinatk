import 'package:drift/drift.dart';

/// Fallback connection stub throwing an explicit error on unsupported Dart runtimes.
QueryExecutor openConnection() {
  // Fail fast if neither dart:io nor dart:js_interop is available
  throw UnsupportedError('No suitable database implementation was found on this platform.');
}
