import 'dart:typed_data';

/// Raw sockets are unavailable in the browser.
Future<void> send(String host, int port, Duration timeout, Uint8List bytes) {
  throw UnsupportedError(
      'Raw TCP requires a native platform. Use CallbackPrinter on web.');
}
