import 'dart:convert';

import 'package:event_scanner/models/scan_history_item.dart';
import 'package:event_scanner/screens/history_screen.dart';
import 'package:event_scanner/services/checkin_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Fetches all-event logs via primary REST route and maps every backend status', () async {
    final statuses = [
      'SUCCESS',
      'ALREADY_VERIFIED',
      'FAILED_INVALID',
      'FAILED_MISSING_DATA',
      'ERROR',
      'MANUAL_LOG',
    ];
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/wp-json/omnimedia/v1/scan-logs');
      expect(request.url.queryParameters, {'limit': '500'});
      return http.Response(
        jsonEncode({
          'success': true,
          'total': 6,
          'data': statuses
              .map(
                (status) => {
                  'id': 12,
                  'registration_id': 'ticket-1',
                  'event_id': 'guwahati-2027',
                  'date_of_event': '2026-11-27',
                  'status': status,
                  'reason': 'Server reason',
                  'logged_at': '2026-11-27 05:24:03',
                  'full_name': status == 'FAILED_INVALID' ? ' ' : 'sumit yadav',
                },
              )
              .toList(),
        }),
        200,
      );
    });
    addTearDown(client.close);
    final service = CheckInService.withClient(client);
    final logs = await service.fetchScanLogs();
    expect(logs.map((e) => e.statusCode), [200, 409, 404, 400, 500, 500]);
    expect(logs.where((e) => e.isVerified).length, 1);
    expect(logs.first.scannedAt, '2026-11-27 05:24:03');
    expect(logs.first.eventId, 'guwahati-2027');
    expect(logs.first.eventDate, '2026-11-27');
    expect(logs.first.message, 'Server reason');
    expect(logs[2].attendeeName, isNull);
    expect(logs[1].checkedInAt, isNull); // Log time is not first check-in time.
  });

  test('Falls back to get_scan_logs.php when primary REST route returns 404', () async {
    final requestedPaths = <String>[];
    final client = MockClient((request) async {
      requestedPaths.add(request.url.path);
      if (request.url.path == '/wp-json/omnimedia/v1/scan-logs') {
        return http.Response('{"code":"rest_no_route"}', 404);
      }
      expect(request.url.path, '/get_scan_logs.php');
      expect(request.url.queryParameters, {'limit': '500'});
      return http.Response(
        jsonEncode({
          'success': true,
          'total': 2,
          'data': [
            {
              'id': 15,
              'registration_id': '',
              'event_id': '',
              'date_of_event': '',
              'status': 'FAILED_MISSING_DATA',
              'reason': 'Incomplete request. registrationId is required.',
              'logged_at': '2026-11-27 12:39:10',
              'full_name': ' ',
            },
            {
              'id': 13,
              'registration_id': 'e76d948d-ab94-48aa-a595-9176a5ff763e',
              'event_id': 'guwahati-2027',
              'date_of_event': '2027-02-27',
              'status': 'SUCCESS',
              'reason': 'Checked in successfully.',
              'logged_at': '2026-11-27 12:30:55',
              'full_name': 'DEEPAK YADAV',
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);
    final service = CheckInService.withClient(client);
    final logs = await service.fetchScanLogs();
    expect(requestedPaths, [
      '/wp-json/omnimedia/v1/scan-logs',
      '/get_scan_logs.php',
    ]);
    expect(logs, hasLength(2));
    expect(logs[0].attendeeName, isNull);
    expect(logs[0].eventId, isNull);
    expect(logs[1].attendeeName, 'DEEPAK YADAV');
    expect(logs[1].isVerified, isTrue);
  });

  testWidgets('HistoryScreen renders server logs including empty fields without layout errors', (tester) async {
    final item = ScanHistoryItem.fromServerJson({
      'id': 13,
      'registration_id': 'e76d948d-ab94-48aa-a595-9176a5ff763e',
      'event_id': 'guwahati-2027',
      'date_of_event': '2027-02-27',
      'status': 'SUCCESS',
      'reason': 'Checked in successfully.',
      'logged_at': '2026-11-27 12:30:55',
      'full_name': 'DEEPAK YADAV',
    });
    expect(item.attendeeName, 'DEEPAK YADAV');
    await tester.pumpWidget(
      const MaterialApp(home: HistoryScreen(isActive: false)),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final body in [
    '<html>Error</html>',
    '{"success":false}',
    '{"success":true,"data":{}}',
  ]) {
    test(
      'Invalid logs response is an error, not an empty history: $body',
      () async {
        final client = MockClient((_) async => http.Response(body, 200));
        addTearDown(client.close);
        await expectLater(
          CheckInService.withClient(client).fetchScanLogs(),
          throwsA(isA<FormatException>()),
        );
      },
    );
  }

  test('Saved event setup is passed in requests', () async {
    SharedPreferences.setMockInitialValues({
      'gate_event_id': 'guwahati-2027',
      'gate_event_date': '2026-11-27',
    });
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        expect(request.url.path, '/wp-json/omnimedia/v1/scan-logs');
        expect(request.url.queryParameters, {'limit': '500'});
        return http.Response('{"success":true,"data":[]}', 200);
      }
      expect(
        request.url.toString(),
        'https://omnimediaevent.com/wp-json/omnimedia/v1/verify-ticket',
      );
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['registrationId'], 'ticket');
      expect(body['eventId'], 'guwahati-2027');
      expect(body['dateOfEvent'], '2026-11-27');
      return http.Response('{"success":true,"message":"Verified"}', 200);
    });
    addTearDown(client.close);
    final service = CheckInService.withClient(client);
    await service.init();
    expect((await service.verifyCheckIn('ticket')).isVerified, isTrue);
    expect(await service.fetchScanLogs(), isEmpty);
  });

  test('Server logs HTTP failure is reported', () async {
    final client = MockClient((_) async => http.Response('', 500));
    addTearDown(client.close);
    await expectLater(
      CheckInService.withClient(client).fetchScanLogs(),
      throwsException,
    );
  });
}
