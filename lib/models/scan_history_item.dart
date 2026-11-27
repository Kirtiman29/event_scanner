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

  factory ScanHistoryItem.fromServerJson(Map<String, dynamic> json) {
    if (json['status'] is! String || json['logged_at'] is! String) {
      throw const FormatException('Invalid scan log record.');
    }
    final status = json['status'] as String;
    final code = switch (status) {
      'SUCCESS' => 200,
      'ALREADY_VERIFIED' => 409,
      'FAILED_INVALID' => 404,
      'FAILED_MISSING_DATA' => 400,
      _ => 500,
    };
    final event = json['event_id']?.toString() ?? json['eventId']?.toString() ?? '';
    final date = json['event_date']?.toString() ??
        json['date']?.toString() ??
        json['eventDate']?.toString();
    return ScanHistoryItem(
      registrationId: json['registration_id']?.toString() ??
          json['registrationId']?.toString() ??
          '',
      scannedAt: json['logged_at'] as String,
      statusCode: code,
      success: status == 'SUCCESS',
      message: '$status: ${json['reason'] ?? ''}',
      attendeeName: json['full_name']?.toString() ?? json['attendeeName']?.toString(),
      eventTitle: event.isEmpty ? null : 'Event $event',
      eventId: event.isEmpty ? null : event,
      eventDate: date,
      checkedInAt: json['checked_in_at']?.toString() ?? json['checkin_time']?.toString(),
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
      registrationId: json['registrationId'] ?? json['registration_id'] ?? '',
      scannedAt: json['scannedAt'] ?? json['logged_at'] ?? '',
      statusCode: json['statusCode'] ?? 0,
      success: json['success'] ?? false,
      message: json['message'] ?? '',
      attendeeName: json['attendeeName'] ?? json['full_name'],
      eventTitle: json['eventTitle'] ?? json['eventName'],
      eventId: json['eventId'] ?? json['event_id'],
      eventDate: json['eventDate'] ?? json['event_date'] ?? json['date'],
      checkedInAt: json['checkedInAt'] ?? json['checkinTime'],
    );
  }
}
