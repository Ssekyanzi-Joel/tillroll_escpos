import 'package:tillroll_escpos/tillroll_escpos.dart';

/// Run with no arguments to preview, or pass a trusted printer's IP to print.
Future<void> main(List<String> args) async {
  final ticket = Receipt.mm58()
    ..text('Kampala Market', bold: true, align: ReceiptAlign.center)
    ..rule()
    ..row('Tea x 2', '4,000')
    ..row('Fruit bowl', '6,500')
    ..rule()
    ..row('TOTAL UGX', '10,500', bold: true)
    ..feed(3);

  print(ticket.preview());
  if (args.length == 1) {
    await NetworkPrinter(args.single).printReceipt(ticket);
  }
}
