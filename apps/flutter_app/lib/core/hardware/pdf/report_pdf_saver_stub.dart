import 'dart:typed_data';

/// Stub file saver for VM/test environments.
Future<String?> saveReportPdfBytes(Uint8List bytes, String filename) async => null;

Future<String?> saveReportFileBytes(
  Uint8List bytes,
  String filename, {
  String mimeType = 'application/octet-stream',
}) async =>
    null;

Future<bool> shareReportPdfBytes(
  Uint8List bytes,
  String filename, {
  String? subject,
  String? body,
}) async =>
    false;
