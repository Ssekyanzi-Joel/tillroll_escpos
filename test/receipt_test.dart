import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:tillroll_escpos/tillroll_escpos.dart';

void main() {
  test('paper profiles and initialization', () {
    expect(Receipt.mm58().columns, 32);
    expect(Receipt.mm80().columns, 48);
    expect(Receipt.mm80().bytes(), [27, 64]);
    expect(() => Receipt(columns: 0, dots: 8), throwsRangeError);
  });

  test('explicit bytes for centered headline then normal left text', () {
    final r = Receipt.mm58()
      ..text('A',
          bold: true,
          doubleHeight: true,
          doubleWidth: true,
          align: ReceiptAlign.center)
      ..text('B');
    expect(r.bytes(), [
      27,
      64,
      27,
      97,
      1,
      27,
      69,
      1,
      29,
      33,
      17,
      65,
      10,
      29,
      33,
      0,
      27,
      69,
      0,
      27,
      97,
      0,
      27,
      97,
      0,
      66,
      10,
      27,
      97,
      0,
    ]);
    expect(r.preview(), '       A\nB\n');
  });

  test('wraps labels without splitting the amount', () {
    final r = Receipt(columns: 12, dots: 144)
      ..row('Market coffee beans', '5,000')
      ..row('Milk', '1,500')
      ..row('Tax', '123456789012');
    expect(r.preview(),
        'Market\ncoffee beans\n       5,000\nMilk   1,500\nTax\n123456789012\n');
  });

  test('all amounts survive wrapping at different paper widths', () {
    for (final width in [8, 32, 42, 48]) {
      for (var n = 0; n < 120; n++) {
        final label = 'X' * n;
        final amount = '9' * (1 + n % width);
        final r = Receipt(columns: width, dots: 384)..row(label, amount);
        final lines = r.preview().trimRight().split('\n');
        expect(lines.last.endsWith(amount), isTrue);
        expect(lines.last.length, width);
        expect(lines.every((line) => line.length <= width), isTrue);
        expect(lines.join().replaceAll(' ', ''), label + amount);
      }
    }
  });

  test('handles explicit breaks, hard wraps and double width', () {
    final r = Receipt(columns: 8, dots: 96)
      ..text('abcdefghij\r\n\nx', doubleWidth: true)
      ..text('R', align: ReceiptAlign.right)
      ..rule('=');
    expect(r.preview(), 'abcd\nefgh\nij\n\nx\n       R\n========\n');
  });

  test('refuses invalid data before modifying existing receipt', () {
    final r = Receipt.mm58()..text('Keep');
    final before = r.bytes();
    for (final text in ['x\x1b@', 'A\nB\x1d', 'x\t', 'ñ', 'x\x7f']) {
      expect(() => r.text(text), throwsFormatException);
    }
    expect(() => r.row('L\nL', '9'), throwsFormatException);
    expect(() => r.row('X', '1' * 33), throwsArgumentError);
    expect(() => r.rule('xx'), throwsArgumentError);
    expect(() => r.feed(256), throwsRangeError);
    expect(r.bytes(), before);
    expect(r.preview(), 'Keep\n');
  });

  test('QR commands use UTF-8 payload length, model 2 and correction M', () {
    final r = Receipt.mm58()..qr('é');
    expect(r.bytes(), [
      27,
      64,
      27,
      97,
      1,
      29,
      40,
      107,
      4,
      0,
      49,
      65,
      50,
      0,
      29,
      40,
      107,
      3,
      0,
      49,
      67,
      4,
      29,
      40,
      107,
      3,
      0,
      49,
      69,
      49,
      29,
      40,
      107,
      5,
      0,
      49,
      80,
      48,
      195,
      169,
      29,
      40,
      107,
      3,
      0,
      49,
      81,
      48,
      27,
      97,
      0,
    ]);
    expect(r.preview(), '[QR]\n');
  });

  test('QR uses both length bytes and validates boundaries', () {
    final r = Receipt.mm80()..qr('a' * 253);
    expect(r.bytes().sublist(33, 35), [0, 1]);
    expect(() => r.qr(''), throwsRangeError);
    expect(() => r.qr('a' * 2332), throwsRangeError);
    expect(() => r.qr('q', moduleSize: 0), throwsRangeError);
  });

  test('raster packs MSB first and starts each new row on a byte', () {
    final r = Receipt.mm58()
      ..raster(
          Uint8List.fromList([
            0,
            255,
            0,
            255,
            127,
            128,
            0,
            0,
            0,
            255,
            255,
            255,
            255,
            255,
            255,
            255,
            0,
            255,
          ]),
          width: 9,
          height: 2);
    expect(r.bytes(), [
      27,
      64,
      27,
      97,
      1,
      29,
      118,
      48,
      0,
      2,
      0,
      2,
      0,
      171,
      128,
      1,
      0,
      27,
      97,
      0
    ]);
    expect(
        () => r.raster(Uint8List(1), width: 2, height: 1), throwsArgumentError);
    expect(() => r.raster(Uint8List(385), width: 385, height: 1),
        throwsRangeError);
  });

  test('snapshots are independent and feeding does not imply cutting', () {
    final r = Receipt.mm80()..feed(3);
    final copy = r.bytes();
    r.cut();
    expect(copy, [27, 64, 27, 100, 3]);
    copy[0] = 0;
    expect(r.bytes(), [27, 64, 27, 100, 3, 29, 86, 1]);
    expect((Receipt.mm58()..cut(PaperCut.full)).bytes(), [27, 64, 29, 86, 0]);
  });

  test('adapter propagates errors and isolates job bytes', () async {
    final r = Receipt.mm58();
    final adapter = CallbackPrinter((bytes) async {
      bytes[0] = 0;
      throw StateError('offline');
    });
    await expectLater(adapter.printReceipt(r), throwsStateError);
    expect(r.bytes(), [27, 64]);
  });

  test('printer endpoint validation', () {
    expect(() => NetworkPrinter('  '), throwsArgumentError);
    expect(() => NetworkPrinter('http://example.com'), throwsArgumentError);
    expect(() => NetworkPrinter('host', port: 0), throwsRangeError);
    expect(() => NetworkPrinter('host', timeout: Duration.zero),
        throwsArgumentError);
    expect(NetworkPrinter(' host ').host, 'host');
  });
}
