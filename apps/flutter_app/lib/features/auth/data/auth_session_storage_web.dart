import 'package:web/web.dart' as web;

const _kAuthStorageKey = 'grocery_erp_auth_session_v1';

/// Reads the persisted auth session JSON synchronously from browser `localStorage`.
String? readStoredAuthJson() {
  try {
    return web.window.localStorage.getItem(_kAuthStorageKey);
  } catch (_) {
    return null;
  }
}

/// Persists the auth session JSON in browser `localStorage`.
void saveStoredAuthJson(String json) {
  try {
    web.window.localStorage.setItem(_kAuthStorageKey, json);
  } catch (_) {}
}

/// Clears the persisted auth session JSON from browser `localStorage`.
void clearStoredAuthJson() {
  try {
    web.window.localStorage.removeItem(_kAuthStorageKey);
  } catch (_) {}
}
