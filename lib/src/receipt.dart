import 'dart:convert';
import 'dart:typed_data';

const _esc = 0x1b;
const _gs = 0x1d;

/// Horizontal alignment for text, QR codes and raster images.
enum ReceiptAlign {
  /// Start at the left margin.
  left,

  /// Center in the printable area.
  center,

  /// End at the right margin.
  right,
}

/// The requested action for a printer equipped with a cutter.
enum PaperCut {
  /// Separate the paper completely.
  full,

  /// Leave a small connection if supported.
  partial,
}

/// Builds one ESC/POS ticket. Each ticket starts with ESC @ (initialize).
///
/// Use cascades to add content. Call [bytes] at any time for a snapshot.
/// Plain text uses printable ASCII. For other scripts, render to [raster].
final class Receipt {
  /// Set the capacity in normal-width characters and printable dots.
  Receipt({required this.columns, required this.dots}) {
    RangeError.checkValueInInterval(columns, 8, 256, 'columns');
    RangeError.checkValueInInterval(dots, 8, 4096, 'dots');
  }

  /// Typical 58 mm paper with a 48 mm printable area at 203 dpi.
  Receipt.mm58() : this(columns: 32, dots: 384);

  /// Typical 80 mm paper with a 72 mm printable area at 203 dpi.
  Receipt.mm80() : this(columns: 48, dots: 576);

  /// Width of the normal text line.
  final int columns;

  /// Maximum printable image width in pixels.
  final int dots;

  final _data = BytesBuilder()..add([_esc, 0x40]);
  final _view = StringBuffer();

  /// Returns independent bytes without clearing this receipt.
  Uint8List bytes() => _data.toBytes();

  /// Monospaced layout with placeholders for QR codes, images and cuts.
  ///
  /// Bold and double-height glyphs appear as regular text.
  String preview() => _view.toString();

  /// Prints text, wrapping at spaces and splitting long words when necessary.
  /// Newlines are explicit breaks. Double-width text has half the capacity.
  void text(
    String value, {
    ReceiptAlign align = ReceiptAlign.left,
    bool bold = false,
    bool doubleWidth = false,
    bool doubleHeight = false,
  }) {
    final lines = value.replaceAll('\r\n', '\n').split('\n');
    for (final line in lines) {
      _checkText(line);
    }
    final size = (doubleWidth ? 16 : 0) | (doubleHeight ? 1 : 0);
    final width = doubleWidth ? columns ~/ 2 : columns;
    _align(align);
    if (bold) _data.add([_esc, 0x45, 1]);
    if (size != 0) _data.add([_gs, 0x21, size]);
    for (final line in lines) {
      for (final part in _wrap(line, width)) {
        _data.add(part.codeUnits);
        _data.addByte(10);
        final spare = width - part.length;
        final pad = switch (align) {
          ReceiptAlign.left => 0,
          ReceiptAlign.center => spare ~/ 2,
          ReceiptAlign.right => spare,
        };
        _view.writeln(' ' * pad + part);
      }
    }
    if (size != 0) _data.add([_gs, 0x21, 0]);
    if (bold) _data.add([_esc, 0x45, 0]);
    _align(ReceiptAlign.left);
  }

  /// Wraps [label] and places [amount] at the right of the final line.
  ///
  /// Amounts are never split or clipped. An amount that leaves no space
  /// for a label goes on its own line. Both inputs must be single-line.
  void row(String label, String amount, {bool bold = false}) {
    _checkText(label);
    _checkText(amount);
    if (amount.length > columns) {
      throw ArgumentError('Amount exceeds the receipt width.');
    }
    final lines = _wrap(label, columns).toList();
    final last = lines.removeLast();
    if (last.isNotEmpty && last.length + 1 + amount.length > columns) {
      lines.add(last);
      lines.add(amount.padLeft(columns));
    } else {
      lines.add(last + amount.padLeft(columns - last.length));
    }
    text(lines.join('\n'), bold: bold);
  }

  /// Adds a line of a single printable ASCII character.
  void rule([String character = '-']) {
    if (character.length != 1) {
      throw ArgumentError('Expected one printable ASCII character.');
    }
    text(character * columns);
  }

  /// Advances by 1 to 255 lines.
  void feed([int lines = 1]) {
    RangeError.checkValueInInterval(lines, 1, 255, 'lines');
    _data.add([_esc, 0x64, lines]);
    _view.write('\n' * lines);
  }

  /// Sends GS V. Call [feed] first for clearance above the cutter.
  void cut([PaperCut mode = PaperCut.partial]) {
    _data.add([_gs, 0x56, mode.index]);
    _view.writeln('[cut]');
  }

  /// Emits a native Model 2 QR code with medium error correction.
  ///
  /// Uses UTF-8 data and a module width of 1 to 16 dots. The printer must
  /// support GS ( k and have enough paper width for the encoded symbol.
  void qr(String value,
      {int moduleSize = 4, ReceiptAlign align = ReceiptAlign.center}) {
    RangeError.checkValueInInterval(moduleSize, 1, 16, 'moduleSize');
    final payload = utf8.encode(value);
    RangeError.checkValueInInterval(payload.length, 1, 2331, 'UTF-8 length');
    if (moduleSize * 21 > dots) {
      throw ArgumentError('Even the smallest QR symbol exceeds the width.');
    }
    _align(align);
    _qrCommand([49, 65, 50, 0]);
    _qrCommand([49, 67, moduleSize]);
    _qrCommand([49, 69, 49]);
    _qrCommand([49, 80, 48, ...payload]);
    _qrCommand([49, 81, 48]);
    _align(ReceiptAlign.left);
    _view.writeln('[QR]');
  }

  void _qrCommand(List<int> body) {
    _data.add([_gs, 40, 107, body.length & 255, body.length >> 8, ...body]);
  }

  /// Prints one row-major 8-bit grayscale plane using GS v 0.
  ///
  /// Each pixel below [threshold] is black. White padding completes each
  /// byte. Resize before calling and split images taller than 2047 rows.
  void raster(Uint8List grayscale,
      {required int width,
      required int height,
      int threshold = 128,
      ReceiptAlign align = ReceiptAlign.center}) {
    RangeError.checkValueInInterval(width, 1, dots, 'width');
    RangeError.checkValueInInterval(height, 1, 2047, 'height');
    RangeError.checkValueInInterval(threshold, 0, 255, 'threshold');
    final stride = (width + 7) ~/ 8;
    if (stride * 8 > dots || grayscale.length != width * height) {
      throw ArgumentError('Check the pixel count and byte-padded image width.');
    }
    final packed = Uint8List(stride * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (grayscale[y * width + x] < threshold) {
          packed[y * stride + (x >> 3)] |= 0x80 >> (x & 7);
        }
      }
    }
    _align(align);
    _data.add([
      _gs,
      118,
      48,
      0,
      stride & 255,
      stride >> 8,
      height & 255,
      height >> 8
    ]);
    _data.add(packed);
    _align(ReceiptAlign.left);
    _view.writeln('[image]');
  }

  void _align(ReceiptAlign align) => _data.add([_esc, 0x61, align.index]);

  static void _checkText(String line) {
    if (line.codeUnits.any((unit) => unit < 32 || unit > 126)) {
      throw FormatException(
          'Expected printable ASCII. Use raster for other scripts.');
    }
  }

  static Iterable<String> _wrap(String line, int width) sync* {
    var start = 0;
    while (line.length - start > width) {
      final boundary = start + width;
      final space = line.lastIndexOf(' ', boundary);
      final end = space > start ? space : boundary;
      yield line.substring(start, end);
      start = end;
      while (start < line.length && line[start] == ' ') {
        start++;
      }
      if (start == line.length) return;
    }
    yield line.substring(start);
  }
}
