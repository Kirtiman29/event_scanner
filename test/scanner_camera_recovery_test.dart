import 'package:event_scanner/screens/scanner_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Retry replaces failed controller and restores camera preview', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel(
      'dev.steenbakker.mobile_scanner/scanner/method',
    );
    const events = MethodChannel(
      'dev.steenbakker.mobile_scanner/scanner/event',
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    var starts = 0;
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'state') return 1;
      if (call.method == 'request') return true;
      if (call.method == 'start') {
        starts++;
        if (starts == 1) {
          throw PlatformException(
            code: 'CameraError',
            message: 'Session failed',
          );
        }
        return {
          'textureId': 1,
          'numberOfCameras': 2,
          'currentTorchState': 0,
          'size': {'width': 640.0, 'height': 480.0},
        };
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(events, null);
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const MaterialApp(home: ScannerScreen()));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Unable to open camera'), findsOneWidget);
    final previous = tester
        .widget<MobileScanner>(find.byType(MobileScanner))
        .controller;
    await tester.tap(find.text('Retry Camera'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final current = tester
        .widget<MobileScanner>(find.byType(MobileScanner))
        .controller;
    expect(identical(previous, current), isFalse);
    expect(starts, 2);
    expect(current!.value.isRunning, isTrue);
    expect(find.text('Unable to open camera'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
