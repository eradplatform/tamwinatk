import 'dart:io';
import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Native (Android / iOS / Windows) print service using the OS print dialog.
Future<bool> printReportPdfBytes(Uint8List bytes, String filename) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return true;
  }
  try {
    return await Printing.layoutPdf(
      name: filename,
      onLayout: (_) async => bytes,
    );
  } catch (e) {
    if (Platform.isAndroid || Platform.isIOS) {
      // Fallback to system share sheet when Android print services are unavailable.
      await Printing.sharePdf(bytes: bytes, filename: filename);
      return true;
    }
    rethrow;
  }
}
