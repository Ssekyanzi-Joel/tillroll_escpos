import 'dart:io';
import 'dart:typed_data';

/// Sends a single job with no retries, even on partial delivery.
Future<void> send(
    String host, int port, Duration timeout, Uint8List bytes) async {
  final socket = await Socket.connect(host, port, timeout: timeout);
  try {
    socket.add(bytes);
    await socket.flush().timeout(timeout);
    await socket.close().timeout(timeout);
  } finally {
    socket.destroy();
  }
}
