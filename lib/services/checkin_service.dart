import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/checkin_response.dart';
import '../models/scan_history_item.dart';

class CheckInService {
  static const String _prefHistoryKey = 'scan_history';
  static const String _prefHapticKey = 'haptic_feedback_enabled';
  static const String _prefSoundKey = 'sound_feedback_enabled';
  static const String _prefEventIdKey = 'gate_event_id';
  static const String _prefEventDateKey = 'gate_event_date';
  static const String defaultApiUrl =
      'https://omnimediaevent.com/wp-json/omnimedia/v1/verify-ticket';
  static const String fallbackApiUrl = 'https://omnimediaevent.com/checkin.php';
  static const String primaryScanLogsUrl =
      'https://omnimediaevent.com/wp-json/omnimedia/v1/scan-logs';
  static const String scanLogsUrl =
      'https://omnimediaevent.com/get_scan_logs.php';

  static final CheckInService _instance = CheckInService._internal();
  factory CheckInService() => _instance;
  CheckInService._internal() : _client = http.Client();

  /// Uses a caller-owned client, allowing API contract tests without live scans.
  CheckInService.withClient(http.Client client) : _client = client;

  final http.Client _client;

  String get apiUrl => defaultApiUrl;

  static String _todayDate() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _eventId = '';
  String get eventId => _eventId;

  String _eventDate = _todayDate();
  String get eventDate => _eventDate;

  bool _useLegacyScanLogsEndpoint = false;

  Future<List<ScanHistoryItem>> fetchScanLogs({int limit = 500}) async {
    if (limit < 1 || limit > 1000) throw ArgumentError.value(limit, 'limit');

    Future<http.Response> getLogs(String baseUrl) {
      final uri = Uri.parse(
        baseUrl,
      ).replace(queryParameters: {'limit': '$limit'});
      return _client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
    }

    var response = await getLogs(
      _useLegacyScanLogsEndpoint ? scanLogsUrl : primaryScanLogsUrl,
    );
    if (!_useLegacyScanLogsEndpoint && response.statusCode == 404) {
      _useLegacyScanLogsEndpoint = true;
      response = await getLogs(scanLogsUrl);
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Unable to load server logs (HTTP ${response.statusCode}).',
      );
    }
    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic> ||
        body['success'] != true ||
        body['data'] is! List) {
      throw const FormatException('Invalid logs response from server.');
    }
    return (body['data'] as List)
        .map(
          (row) => ScanHistoryItem.fromServerJson(row as Map<String, dynamic>),
        )
        .toList();
  }

  bool _isHapticEnabled = true;
  bool get isHapticEnabled => _isHapticEnabled;

  bool _isSoundEnabled = true;
  bool get isSoundEnabled => _isSoundEnabled;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isHapticEnabled = prefs.getBool(_prefHapticKey) ?? true;
    _isSoundEnabled = prefs.getBool(_prefSoundKey) ?? true;
    _eventId = (prefs.getString(_prefEventIdKey) ?? '').trim();
    _eventDate = prefs.getString(_prefEventDateKey) ?? _todayDate();
  }

  Future<void> setEventConfig({
    required String eventId,
    required String eventDate,
  }) async {
    _eventId = eventId.trim();
    _eventDate = eventDate.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefEventIdKey, _eventId);
    await prefs.setString(_prefEventDateKey, _eventDate);
  }

  Future<void> setHapticEnabled(bool enabled) async {
    _isHapticEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefHapticKey, enabled);
  }

  Future<void> setSoundEnabled(bool enabled) async {
    _isSoundEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefSoundKey, enabled);
  }

  /// Extracts the registration ID from raw barcode/QR string.
  String extractRegistrationId(String rawScannedCode) {
    final trimmed = rawScannedCode.trim();

    // 1. JSON string
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map && decoded.containsKey('registrationId')) {
          return decoded['registrationId'].toString();
        }
        if (decoded is Map && decoded.containsKey('reg_id')) {
          return decoded['reg_id'].toString();
        }
        if (decoded is Map && decoded.containsKey('id')) {
          return decoded['id'].toString();
        }
      } catch (_) {}
    }

    // 2. URL containing ?id= or ?registrationId= or ?reg_id=
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.contains('?id=') ||
        trimmed.contains('&id=') ||
        trimmed.contains('?reg_id=') ||
        trimmed.contains('&reg_id=')) {
      try {
        final uri = Uri.parse(trimmed);
        if (uri.queryParameters.containsKey('id')) {
          return uri.queryParameters['id']!;
        }
        if (uri.queryParameters.containsKey('registrationId')) {
          return uri.queryParameters['registrationId']!;
        }
        if (uri.queryParameters.containsKey('reg_id')) {
          return uri.queryParameters['reg_id']!;
        }
        if (uri.pathSegments.isNotEmpty) {
          final lastSegment = uri.pathSegments.last;
          if (lastSegment.length >= 32) {
            return lastSegment;
          }
        }
      } catch (_) {}
    }

    // 3. Direct UUID
    return trimmed;
  }

  /// Performs POST request to the Omnimedia ticket verification API.
  Future<CheckInResponse> verifyCheckIn(String registrationId) async {
    final cleanId = extractRegistrationId(registrationId).trim();

    if (cleanId.isEmpty) {
      return CheckInResponse(
        success: false,
        message: 'Incomplete request. registrationId is required.',
        statusCode: 400,
      );
    }

    final configuredEventId = _eventId.isEmpty ? null : _eventId;
    final configuredEventDate = _eventDate.isEmpty ? null : _eventDate;

    try {
      final payload = <String, dynamic>{
        'registrationId': cleanId,
        'eventId': ?configuredEventId,
        'dateOfEvent': ?configuredEventDate,
      };

      final response = await _client
          .post(
            Uri.parse(apiUrl),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));

      Map<String, dynamic> data;
      try {
        data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] is! bool || data['message'] is! String) {
          throw const FormatException('Invalid check-in response');
        }
      } catch (e) {
        data = {
          'success': false,
          'message':
              'Invalid response from server (HTTP ${response.statusCode}). Entry not confirmed.',
        };
      }

      final checkInResponse = CheckInResponse.fromJson(
        data,
        response.statusCode,
        fallbackEventId: configuredEventId,
        fallbackEventDate: configuredEventDate,
      );

      // Save to local scan history
      await _addToHistory(cleanId, checkInResponse);

      return checkInResponse;
    } catch (e) {
      final errorResponse = CheckInResponse(
        success: false,
        message:
            'Unable to confirm check-in. Check your connection and retry. '
            'If the first request was recorded, the server will return Already Checked In.',
        eventId: configuredEventId,
        eventDate: configuredEventDate,
        statusCode: 0,
      );
      await _addToHistory(cleanId, errorResponse);
      return errorResponse;
    }
  }

  Future<void> _addToHistory(String regId, CheckInResponse response) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getStringList(_prefHistoryKey) ?? [];

      final newItem = ScanHistoryItem.fromCheckInResponse(regId, response);
      historyJson.insert(0, jsonEncode(newItem.toJson()));

      if (historyJson.length > 500) {
        historyJson.removeRange(500, historyJson.length);
      }

      await prefs.setStringList(_prefHistoryKey, historyJson);
    } catch (_) {}
  }

  Future<List<ScanHistoryItem>> getHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getStringList(_prefHistoryKey) ?? [];
      return historyJson
          .map((itemStr) => ScanHistoryItem.fromJson(jsonDecode(itemStr)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefHistoryKey);
  }

  Future<int> getVerifiedCount() async {
    final list = await getHistory();
    return list.where((item) => item.isVerified).length;
  }
}
