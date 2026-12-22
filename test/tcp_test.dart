@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tillroll_escpos/tillroll_escpos.dart';

void main() {
  test('loopback printer receives exactly one complete ticket and EOF',
      () async {
    expect(NetworkPrinter.supported, isTrue);
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final received = server.first.then((client) async {
      try {
        return await client.expand((chunk) => chunk).toList();
      } finally {
        client.destroy();
      }
    });
    final r = Receipt.mm58()
      ..text('TEST')
      ..row('Tea', '500')
      ..qr('ABC')
      ..feed(3);
    final expected = r.bytes();
    final job = NetworkPrinter(server.address.address, port: server.port)
        .printReceipt(r);
    r.text('Next job');
    await job;
    expect(await received.timeout(const Duration(seconds: 5)), expected);
  });
}
