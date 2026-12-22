# Tillroll ESC/POS

Build a thermal receipt in Flutter or Dart, preview its text, then send the same
ticket to an ESC/POS printer. No runtime dependencies or native plugin required
for network printing.

```text
         Kampala Market
--------------------------------
Tea x 2                    4,000
Fruit bowl                 6,500
--------------------------------
TOTAL UGX                 10,500
```

## Quick start

Run `flutter pub add tillroll_escpos` in your Flutter app, or
`dart pub add tillroll_escpos` in a Dart project. Requires Dart 3.6 or newer.

```dart
import 'package:tillroll_escpos/tillroll_escpos.dart';

Future<void> printSale(String printerIp) async {
  final ticket = Receipt.mm58()
    ..text('Kampala Market', bold: true, align: ReceiptAlign.center)
    ..rule()
    ..row('Tea x 2', '4,000')
    ..row('Fruit bowl', '6,500')
    ..rule()
    ..row('TOTAL UGX', '10,500', bold: true)
    ..feed(3);

  print(ticket.preview());
  await NetworkPrinter(printerIp).printReceipt(ticket);
}
```

Use a monospaced font to show `ticket.preview()` in Flutter. The preview uses
placeholders for graphics, QR codes and cuts. It shows character placement,
without simulating font weights, glyph size or paper margins.

## Pick a paper profile

| Constructor | Text columns | Printable dots |
| --- | ---: | ---: |
| `Receipt.mm58()` | 32 | 384 |
| `Receipt.mm80()` | 48 | 576 |
| `Receipt(columns: 42, dots: 512)` | 42 | 512 |

Check the printer's self-test page for the printable width and font. Each
ticket starts with ESC @. Text is printable ASCII with optional line breaks.
Unexpected control characters and non-ASCII text throw `FormatException`.
For other scripts, render text to a grayscale bitmap in your app.

`row(label, amount)` moves the amount to a separate line if it cannot fit next
to the label. It throws if the amount alone exceeds the paper width. Pass
formatted amounts as strings. Your app handles currency, arithmetic and rounding.

## QR codes, images and cutting

```dart
import 'dart:typed_data';
import 'package:tillroll_escpos/tillroll_escpos.dart';

Receipt pickupTicket(Uint8List logo) {
  return Receipt.mm80()
    ..raster(logo, width: 128, height: 48)
    ..text('Order 0142', doubleHeight: true, align: ReceiptAlign.center)
    ..feed()
    ..qr('ORDER-0142', moduleSize: 5)
    ..feed(4)
    ..cut(PaperCut.partial);
}
```

- Supply exactly one grayscale byte per pixel, row by row. A 128 × 48 image
  takes 6,144 bytes. Pixel values under 128 print black by default. The input
  is raw pixels, not a PNG or JPEG file. The image must fit after byte padding.
- QR uses native GS ( k, Model 2, medium error correction and UTF-8 payloads.
  Leave clear space around the symbol. Large payloads may exceed the printer's
  capacity or paper width even if they pass the byte limit. Try a shorter
  payload or smaller modules.
- Raster printing uses GS v 0. QR, raster, alignment and cut support vary by
  firmware. Omit `cut()` on printers with a tear bar. Test on your model
  before putting it into service.

## Choose a connection

**Wi-Fi or Ethernet** — Use `NetworkPrinter('192.168.1.50', port: 9100)`
with a printer that accepts raw TCP on a trusted LAN. This opens a fresh
socket per job. It does not use IPP, discover devices or install OS drivers.
Check platform permissions, including Android internet access, Apple local
network access and the macOS outgoing network entitlement for sandboxed apps.
Browsers can build and preview tickets but cannot open raw TCP sockets.
Check `NetworkPrinter.supported` before showing a network print button.

**Bluetooth, USB or a print service** — Connect through your chosen plugin,
then pass its writer to the adapter, or use `ticket.bytes()` directly.

```dart
import 'dart:typed_data';
import 'package:tillroll_escpos/tillroll_escpos.dart';

Future<void> sendToPlugin(
  Receipt ticket,
  Future<void> Function(Uint8List) writeBytes,
) async {
  await CallbackPrinter(writeBytes).printReceipt(ticket);
}
```

The plugin is responsible for discovery, pairing, permissions, chunk sizes,
flow control and disconnection. Both adapters take independent byte snapshots.
Await each job before starting the next. A successful write does not confirm
paper output. If a transfer fails, check the printer before retrying to avoid
duplicate receipts. Raw TCP provides no encryption or authentication.

## Try the examples from a clone

```sh
dart pub get
dart run example/example.dart
cd example
flutter pub get
flutter run -d chrome
```

The Dart example only previews unless you pass a printer IP as an argument.
The browser demo switches paper sizes without sending data. For a native demo,
copy `example/lib/main.dart` into a Flutter app with this package installed and
configure the network permissions for your target.

## Development

```sh
dart analyze --fatal-infos
dart test
cd example
flutter test
```

Tests cover byte sequences, width boundaries, a loopback TCP server and the
Flutter preview. Physical printer compatibility is unverified. When reporting
an issue, include the printer model, paper width and a minimal sample without
customer data.

[Source and issues](https://github.com/Ssekyanzi-Joel/tillroll_escpos) · MIT licence
