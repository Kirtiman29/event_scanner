import 'package:event_scanner/models/checkin_response.dart';
import 'package:event_scanner/widgets/checkin_result_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final retry in [true, false]) {
    testWidgets('Offline result closes and returns retry=$retry', (
      tester,
    ) async {
      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await CheckInResultSheet.show(
                    context: context,
                    response: CheckInResponse(
                      success: false,
                      message: 'Offline',
                      statusCode: 0,
                    ),
                    registrationId: 'ticket-1',
                  );
                },
                child: const Text('Open result'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open result'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(retry ? 'Retry Verification' : 'Close'));
      await tester.pumpAndSettle();
      expect(result, retry);
      expect(find.byType(CheckInResultSheet), findsNothing);
      // A subsequent result can be opened after the first is dismissed.
      await tester.tap(find.text('Open result'));
      await tester.pumpAndSettle();
      expect(find.byType(CheckInResultSheet), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
