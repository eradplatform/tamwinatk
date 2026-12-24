/// Conditional platform export selecting native SQLite on IO platforms
/// and Wasm/IndexedDB on Web browsers, falling back to an explicit error elsewhere.
library;

export 'unsupported.dart'
    if (dart.library.io) 'native.dart'
    if (dart.library.js_interop) 'web.dart';
