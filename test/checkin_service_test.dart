import 'dart:convert';

import 'package:event_scanner/services/checkin_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const id = 'c276bc38-3486-4f4a-8106-9bf3710feef0';
  Future<CheckInService> configured(http.Client client) async {
    final service = CheckInService.withClient(client);
    return service;
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'QR link becomes POST JSON to primary REST endpoint, never a GET',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), CheckInService.defaultApiUrl);
        expect(
          request.url.toString(),
          'https://omnimediaevent.com/wp-json/omnimedia/v1/verify-ticket',
        );
        expect(request.headers['content-type'], 'application/json');
        expect(request.headers['accept'], 'application/json');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['registrationId'], id);
        expect(body.containsKey('eventId'), isFalse);
        expect(body['dateOfEvent'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Attendance verified successfully.',
            'attendeeName': 'sumit yadav',
            'eventTitle': 'REconnect Summit & Expo 2027 Guwahati',
            'checkedInAt': '2026-11-27 05:24:03',
          }),
          200,
        );
      });
      addTearDown(client.close);
      final service = await configured(client);
      final result = await service.verifyCheckIn('/checkin.php?id=$id');
      expect(result.isVerified, isTrue);
      expect(result.attendeeName, 'sumit yadav');
      expect(result.eventTitle, 'REconnect Summit & Expo 2027 Guwahati');
      expect(result.checkedInAt, '2026-11-27 05:24:03');
      expect(await service.getVerifiedCount(), 1);
    },
  );

  for (final code in [409, 404, 400, 405]) {
    test('HTTP $code is rejected and preserves server details', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'success': false,
            'message': 'Server rejection',
            if (code == 409) 'checkedInAt': '2026-09-17 09:14:22',
          }),
          code,
        ),
      );
      addTearDown(client.close);
      final service = await configured(client);
      final result = await service.verifyCheckIn(id);
      expect(result.statusCode, code);
      expect(result.isVerified, isFalse);
      expect(result.message, 'Server rejection');
      if (code == 409) {
        expect(result.isAlreadyCheckedIn, isTrue);
        expect(result.checkedInAt, '2026-09-17 09:14:22');
      }
      expect(await service.getVerifiedCount(), 0);
    });
  }

  for (final body in [
    '<html>Proxy error</html>',
    '[]',
    '{}',
    '{"success":false,"message":"Rejected"}',
    '{"success":"true","message":"Invalid payload"}',
  ]) {
    test(
      'HTTP 200 with unconfirmed payload is never approved: $body',
      () async {
        final client = MockClient((_) async => http.Response(body, 200));
        addTearDown(client.close);
        final service = await configured(client);
        expect((await service.verifyCheckIn(id)).isVerified, isFalse);
        expect(await service.getVerifiedCount(), 0);
        expect((await service.getHistory()).single.isVerified, isFalse);
      },
    );
  }

  test('Empty ID is rejected without sending a request', () async {
    final client = MockClient((_) async {
      fail('Empty registration must not be sent');
    });
    addTearDown(client.close);
    final result = await CheckInService.withClient(client).verifyCheckIn('  ');
    expect(result.isBadRequest, isTrue);
  });

  test('Network failure does not approve or automatically retry', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      throw http.ClientException('Offline');
    });
    addTearDown(client.close);
    final result = await (await configured(client)).verifyCheckIn(id);
    expect(result.statusCode, 0);
    expect(result.isVerified, isFalse);
    expect(calls, 1);
  });
}
