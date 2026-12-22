import 'package:flutter/material.dart';
import 'package:tillroll_escpos/tillroll_escpos.dart';

void main() => runApp(const TillrollDemo());

Receipt sampleReceipt({required bool wide}) {
  return (wide ? Receipt.mm80() : Receipt.mm58())
    ..text('Kampala Market', bold: true, align: ReceiptAlign.center)
    ..text('TEST RECEIPT   #0142', align: ReceiptAlign.center)
    ..rule()
    ..row('2 x Tea', '4,000')
    ..row('1 x Fresh fruit bowl', '6,500')
    ..rule()
    ..row('TOTAL UGX', '10,500', bold: true)
    ..row('Cash', '20,000')
    ..row('Change', '9,500')
    ..feed()
    ..text('Thank you!', align: ReceiptAlign.center)
    ..feed(3);
}

class TillrollDemo extends StatelessWidget {
  const TillrollDemo({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xff005b49)),
        home: const PrintPage(),
      );
}

class PrintPage extends StatefulWidget {
  const PrintPage({super.key});

  @override
  State<PrintPage> createState() => _PrintPageState();
}

class _PrintPageState extends State<PrintPage> {
  final _host = TextEditingController();
  bool _wide = false;
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  Future<void> _send(Receipt job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    String message;
    try {
      await NetworkPrinter(_host.text).printReceipt(job);
      message = 'Sent. Check the printer for your ticket.';
    } on ArgumentError {
      message = 'Enter an IP address or host without a URL scheme.';
    } catch (_) {
      message =
          'Could not confirm delivery. Check the printer before retrying.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = sampleReceipt(wide: _wide);
    return Scaffold(
      backgroundColor: const Color(0xffedf2ef),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tillroll',
                      style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 16),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('58 mm')),
                      ButtonSegment(value: true, label: Text('80 mm')),
                    ],
                    selected: {_wide},
                    onSelectionChanged: _busy
                        ? null
                        : (values) {
                            setState(() {
                              _wide = values.single;
                              _status = null;
                            });
                          },
                  ),
                  const SizedBox(height: 20),
                  Material(
                    elevation: 2,
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          receipt.preview().trimRight(),
                          style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 15,
                              height: 1.55),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (NetworkPrinter.supported) ...[
                    TextField(
                      controller: _host,
                      enabled: !_busy,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Printer IP or hostname',
                        border: OutlineInputBorder(),
                        helperText:
                            'Raw TCP on port 9100 • trusted networks only',
                      ),
                      onChanged: (_) => setState(() => _status = null),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy || _host.text.trim().isEmpty
                          ? null
                          : () => _send(receipt),
                      child: Text(_busy ? 'Sending…' : 'Print test receipt'),
                    ),
                  ] else
                    const Text(
                        'Preview only. Open on a native device for TCP printing.'),
                  if (_status != null) Text(_status!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
