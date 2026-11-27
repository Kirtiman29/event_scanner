import 'dart:convert';

import 'package:event_scanner/services/checkin_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Fetches all-event logs and maps every backend status', () async {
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
      expect(request.url.path, '/wordpress/get_scan_logs.php');
      expect(request.url.queryParameters, {'limit': '100'});
      return http.Response(
        jsonEncode({
          'success': true,
          'total_records': 6,
          'data': statuses
              .map(
                (status) => {
                  'registration_id': 'ticket-1',
                  'event_id': '8',
                  'status': status,
                  'reason': 'Server reason',
                  'logged_at': '2026-09-19 09:00:00',
                  'full_name': status == 'FAILED_INVALID' ? null : 'Jane Doe',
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
    expect(logs.first.scannedAt, '2026-09-19 09:00:00');
    expect(logs[2].attendeeName, isNull);
    expect(logs[1].checkedInAt, isNull); // Log time is not first check-in time.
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
      'gate_event_id': '8',
      'gate_event_date': '2026-09-19',
    });
    final client = MockClient((request) async {
      if (request.method == 'GET') {
        expect(request.url.queryParameters, {'limit': '100'});
        return http.Response('{"success":true,"data":[]}', 200);
      }
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['reg_id'], 'ticket');
      expect(body['event_id'], '8');
      expect(body['date_of_event'], '2026-09-19');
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
