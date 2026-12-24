import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/storage/local_kv_storage.dart';

/// Application entry point initializing Flutter bindings and Riverpod root scope.
Future<void> main() async {
  // Ensure platform channels and Flutter engine bindings are ready before runApp
  WidgetsFlutterBinding.ensureInitialized();
  await initLocalKvStorage();
  // Mount root Riverpod ProviderScope wrapping GroceryErpApp
  runApp(const ProviderScope(child: GroceryErpApp()));
}
