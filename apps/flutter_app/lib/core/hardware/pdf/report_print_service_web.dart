import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

/// Web print service that renders the generated PDF inside a hidden iframe
/// and invokes the browser print dialog directly without external CDN scripts.
Future<bool> printReportPdfBytes(Uint8List bytes, String filename) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement
    ..style.position = 'fixed'
    ..style.right = '0'
    ..style.bottom = '0'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = '0'
    ..src = url;

  final completer = Completer<bool>();
  iframe.onLoad.first.then((_) {
    try {
      iframe.contentWindow?.focus();
      iframe.contentWindow?.print();
      if (!completer.isCompleted) completer.complete(true);
    } catch (e) {
      if (!completer.isCompleted) completer.completeError(e);
    } finally {
      Future<void>.delayed(const Duration(seconds: 60), () {
        iframe.remove();
        web.URL.revokeObjectURL(url);
      });
    }
  });

  web.document.body?.append(iframe);
  return completer.future.timeout(
    const Duration(seconds: 15),
    onTimeout: () {
      iframe.remove();
      web.URL.revokeObjectURL(url);
      throw StateError('Browser print frame timed out');
    },
  );
}
