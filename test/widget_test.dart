// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:event_scanner/main.dart';

void main() {
  testWidgets('App renders splash screen and navigates smoke test', (
    WidgetTester tester,
  ) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const EventScannerApp());

    // Verify that splash screen title is present initially
    expect(find.text('Event Gate Scanner'), findsOneWidget);

    // Advance timer past splash screen duration
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 700));

    // Verify that the bottom navigation items are now present
    expect(find.text('Scanner'), findsOneWidget);
    expect(find.text('Logs & Entry'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
