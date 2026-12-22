import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tillroll_example/main.dart';

void main() {
  testWidgets('preview switches paper size and requires a host to print',
      (tester) async {
    await tester.pumpWidget(const TillrollDemo());
    expect(find.textContaining('-' * 32), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await tester.tap(find.text('80 mm'));
    await tester.pumpAndSettle();
    expect(find.textContaining('-' * 48), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'http://bad');
    await tester.pump();
    await tester.ensureVisible(find.text('Print test receipt'));
    await tester.tap(find.text('Print test receipt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter an IP address'), findsOneWidget);
  });
}
