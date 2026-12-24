/// Non-web (VM / desktop / test) in-memory fallback for auth session persistence.
String? readStoredAuthJson() => null;

void saveStoredAuthJson(String json) {}

void clearStoredAuthJson() {}
