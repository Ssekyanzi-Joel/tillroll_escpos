import 'dart:typed_data';

import 'receipt.dart';
import 'tcp_stub.dart' if (dart.library.io) 'tcp_io.dart' as transport;

/// An asynchronous printer connection. Wait for each job before sending another.
abstract interface class ReceiptPrinter {
  /// Sends one snapshot. Completion does not guarantee physical printing.
  Future<void> printReceipt(Receipt receipt);
}

/// Bridges a Bluetooth, USB or other plugin's byte writer to [ReceiptPrinter].
final class CallbackPrinter implements ReceiptPrinter {
  /// The callback owns connection management, chunking and error reporting.
  const CallbackPrinter(this.write);

  /// Receives an independent copy of the complete job.
  final Future<void> Function(Uint8List bytes) write;

  @override
  Future<void> printReceipt(Receipt receipt) async {
    await write(receipt.bytes());
  }
}

/// Sends a ticket over a new raw TCP connection on native platforms.
///
/// Only use on a trusted network. The printer protocol has no authentication
/// or encryption. On web, [printReceipt] throws [UnsupportedError].
final class NetworkPrinter implements ReceiptPrinter {
  /// Creates a printer at a host name or IP address. Do not include a scheme.
  NetworkPrinter(String host,
      {this.port = 9100, this.timeout = const Duration(seconds: 5)})
      : host = host.trim() {
    if (this.host.isEmpty || this.host.contains(RegExp(r'[\s/]'))) {
      throw ArgumentError('Expected a printer hostname or IP address.');
    }
    RangeError.checkValueInInterval(port, 1, 65535, 'port');
    if (timeout <= Duration.zero) {
      throw ArgumentError('Timeout must be positive.');
    }
  }

  /// Hostname or IP address of the thermal printer.
  final String host;

  /// TCP port for raw printing.
  final int port;

  /// Limit applied separately to connecting, flushing and closing.
  final Duration timeout;

  /// Whether this platform supports raw sockets.
  static const supported = bool.fromEnvironment('dart.library.io');

  @override
  Future<void> printReceipt(Receipt receipt) async {
    await transport.send(host, port, timeout, receipt.bytes());
  }
}
