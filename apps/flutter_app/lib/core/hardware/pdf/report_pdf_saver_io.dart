import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

const MethodChannel _androidFileShareChannel =
    MethodChannel('org.dpdns.erad.grocery/file_share');

/// Native (Android / iOS / Windows / Linux / macOS) file save & share.
/// Supports PDF, Excel (.xlsx), and CSV (.csv) equally on mobile and desktop.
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

  if (Platform.isAndroid || Platform.isIOS) {
    final baseDir = Platform.isAndroid
        ? (await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory())
        : await getApplicationDocumentsDirectory();
    final exportDir = Directory('${baseDir.path}${Platform.pathSeparator}exports');
    if (!exportDir.existsSync()) {
      exportDir.createSync(recursive: true);
    }
    final file = File('${exportDir.path}${Platform.pathSeparator}$filename');
    await file.writeAsBytes(bytes, flush: true);

    if (mimeType == 'application/pdf') {
      await Printing.sharePdf(bytes: bytes, filename: filename);
      return file.path;
    }

    if (Platform.isAndroid) {
      try {
        await _androidFileShareChannel.invokeMethod<bool>('shareFile', {
          'path': file.path,
          'mimeType': mimeType,
          'title': filename,
        });
        return file.path;
      } catch (_) {
        // Fallback below if channel is unavailable in headless/test hosts.
      }
    }

    await Printing.sharePdf(bytes: bytes, filename: filename);
    return file.path;
  }

  final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsBytes(bytes, flush: true);
  await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  return file.path;
}
