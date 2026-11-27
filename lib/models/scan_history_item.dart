import 'checkin_response.dart';

class ScanHistoryItem {
  final String registrationId;
  final String scannedAt;
  final int statusCode;
  final bool success;
  final String message;
  final String? attendeeName;
  final String? eventTitle;
  final String? eventId;
  final String? eventDate;
  final String? checkedInAt;

  bool get isVerified => statusCode == 200 && success;

  static String? _cleanText(dynamic value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  factory ScanHistoryItem.fromServerJson(Map<String, dynamic> json) {
    if (json['status'] is! String || json['logged_at'] is! String) {
      throw const FormatException('Invalid scan log record.');
    }
    final status = json['status'] as String;
    final code = switch (status) {
      'SUCCESS' => 200,
      'ALREADY_VERIFIED' || 'DUPLICATE' => 409,
      'FAILED_INVALID' || 'FAILED' || 'FAILED_EVENT_MISMATCH' => 404,
      'FAILED_MISSING_DATA' => 400,
      _ => 500,
    };
    final event = _cleanText(json['event_id'] ?? json['eventId']);
    final date = _cleanText(
      json['date_of_event'] ??
          json['dateOfEvent'] ??
          json['event_date'] ??
          json['date'] ??
          json['eventDate'],
    );
    final eventTitle = _cleanText(json['event_title'] ?? json['eventTitle']);
    final reason = _cleanText(json['reason']);
    return ScanHistoryItem(
      registrationId: _cleanText(
            json['registration_id'] ?? json['registrationId'],
          ) ??
          '',
      scannedAt: json['logged_at'] as String,
      statusCode: code,
      success: status == 'SUCCESS',
      message: reason ?? status,
      attendeeName: _cleanText(json['full_name'] ?? json['attendeeName']),
      eventTitle: eventTitle,
      eventId: event,
      eventDate: date,
      checkedInAt: _cleanText(json['checked_in_at'] ?? json['checkin_time']),
    );
  }

  ScanHistoryItem({
    required this.registrationId,
    required this.scannedAt,
    required this.statusCode,
    required this.success,
    required this.message,
    this.attendeeName,
    this.eventTitle,
    this.eventId,
    this.eventDate,
    this.checkedInAt,
  });

  factory ScanHistoryItem.fromCheckInResponse(
    String registrationId,
    CheckInResponse response,
  ) {
    return ScanHistoryItem(
      registrationId: registrationId,
      scannedAt: DateTime.now().toIso8601String(),
      statusCode: response.statusCode,
      success: response.success,
      message: response.message,
      attendeeName: response.attendeeName,
      eventTitle: response.eventTitle,
      eventId: response.eventId,
      eventDate: response.eventDate,
      checkedInAt: response.checkedInAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'registrationId': registrationId,
      'scannedAt': scannedAt,
      'statusCode': statusCode,
      'success': success,
      'message': message,
      'attendeeName': attendeeName,
      'eventTitle': eventTitle,
      'eventId': eventId,
      'eventDate': eventDate,
      'checkedInAt': checkedInAt,
    };
  }

  factory ScanHistoryItem.fromJson(Map<String, dynamic> json) {
    return ScanHistoryItem(
      registrationId: _cleanText(
            json['registrationId'] ?? json['registration_id'],
          ) ??
          '',
      scannedAt: json['scannedAt'] ?? json['logged_at'] ?? '',
      statusCode: json['statusCode'] ?? 0,
      success: json['success'] ?? false,
      message: json['message'] ?? '',
      attendeeName: _cleanText(json['attendeeName'] ?? json['full_name']),
      eventTitle: _cleanText(json['eventTitle'] ?? json['eventName']),
      eventId: _cleanText(json['eventId'] ?? json['event_id']),
      eventDate: _cleanText(
        json['date_of_event'] ??
            json['dateOfEvent'] ??
            json['eventDate'] ??
            json['event_date'] ??
            json['date'],
      ),
      checkedInAt: _cleanText(json['checkedInAt'] ?? json['checkinTime']),
    );
  }
}
