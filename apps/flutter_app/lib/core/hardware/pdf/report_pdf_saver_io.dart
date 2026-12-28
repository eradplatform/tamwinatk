import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

/// Native (Android / iOS / Windows) file save & share.
Future<String?> saveReportPdfBytes(Uint8List bytes, String filename) =>
    saveReportFileBytes(bytes, filename, mimeType: 'application/pdf');

Future<String?> saveReportFileBytes(
  Uint8List bytes,
  String filename, {
  String mimeType = 'application/octet-stream',
}) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return filename;
  }
  if ((Platform.isAndroid || Platform.isIOS) && mimeType == 'application/pdf') {
    await Printing.sharePdf(bytes: bytes, filename: filename);
    return filename;
  }
  final dir = (Platform.isAndroid || Platform.isIOS)
      ? await getTemporaryDirectory()
      : (await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory());
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsBytes(bytes, flush: true);
  await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  return file.path;
}

/// Shares a PDF via the OS share sheet (WhatsApp, Telegram, Email, etc.).
Future<bool> shareReportPdfBytes(
  Uint8List bytes,
  String filename, {
  String? subject,
  String? body,
}) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return true;
  }
  return Printing.sharePdf(
    bytes: bytes,
    filename: filename,
    subject: subject,
    body: body,
  );
}
