Future<void> initLocalKvStorage() async {}

final Map<String, String> _mem = {};
String? readLocalKv(String key) => _mem[key];
void writeLocalKv(String key, String value) => _mem[key] = value;
void deleteLocalKv(String key) => _mem.remove(key);
