import 'package:web/web.dart' as web;

Future<void> initLocalKvStorage() async {}

String? readLocalKv(String key) {
  try {
    return web.window.localStorage.getItem('tmw_$key');
  } catch (_) {
    return null;
  }
}

void writeLocalKv(String key, String value) {
  try {
    web.window.localStorage.setItem('tmw_$key', value);
  } catch (_) {}
}

void deleteLocalKv(String key) {
  try {
    web.window.localStorage.removeItem('tmw_$key');
  } catch (_) {}
}
