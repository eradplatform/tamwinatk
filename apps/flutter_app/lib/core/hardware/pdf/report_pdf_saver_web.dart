import 'dart:js_interop';
import 'dart:typed_data';
import 'package:printing/printing.dart';
import 'package:web/web.dart' as web;

/// Web file download via Blob + temporary anchor click.
Future<String?> saveReportPdfBytes(Uint8List bytes, String filename) =>
    saveReportFileBytes(bytes, filename, mimeType: 'application/pdf');

Future<String?> saveReportFileBytes(
  Uint8List bytes,
  String filename, {
  String mimeType = 'application/octet-stream',
}) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = filename;
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return filename;
}

/// Shares PDF via Web Share API when supported, falling back to file download.
Future<bool> shareReportPdfBytes(
  Uint8List bytes,
  String filename, {
  String? subject,
  String? body,
}) async {
  try {
    return await Printing.sharePdf(
      bytes: bytes,
      filename: filename,
      subject: subject,
      body: body,
    );
  } catch (_) {
    await saveReportPdfBytes(bytes, filename);
    return true;
  }
}
