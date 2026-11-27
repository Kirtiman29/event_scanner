class CheckInResponse {
  final bool success;
  final String message;
  final String? attendeeName;
  final String? eventTitle;
  final String? eventId;
  final String? eventDate;
  final String? checkedInAt;
  final int statusCode;

  CheckInResponse({
    required this.success,
    required this.message,
    this.attendeeName,
    this.eventTitle,
    this.eventId,
    this.eventDate,
    this.checkedInAt,
    required this.statusCode,
  });

  static String? _cleanText(dynamic value) {
    final text = value?.toString().trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  factory CheckInResponse.fromJson(
    Map<String, dynamic> json,
    int statusCode, {
    String? fallbackEventId,
    String? fallbackEventDate,
  }) {
    final dataMap = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : (json['data'] is Map
            ? Map<String, dynamic>.from(json['data'] as Map)
            : null);

    final attendee = json['attendeeName'] ??
        json['name'] ??
        json['fullName'] ??
        json['full_name'] ??
        dataMap?['attendeeName'] ??
        dataMap?['name'] ??
        dataMap?['fullName'] ??
        dataMap?['full_name'];

    final event = json['eventTitle'] ??
        json['eventName'] ??
        json['event_name'] ??
        json['title'] ??
        dataMap?['eventTitle'] ??
        dataMap?['eventName'] ??
        dataMap?['event_name'] ??
        dataMap?['title'];

    final evId = json['eventId'] ??
        json['event_id'] ??
        dataMap?['eventId'] ??
        dataMap?['event_id'] ??
        fallbackEventId;

    final evDate = json['dateOfEvent'] ??
        json['date_of_event'] ??
        json['eventDate'] ??
        json['event_date'] ??
        json['date'] ??
        dataMap?['dateOfEvent'] ??
        dataMap?['date_of_event'] ??
        dataMap?['eventDate'] ??
        dataMap?['event_date'] ??
        dataMap?['date'] ??
        fallbackEventDate;

    final checkIn = json['checkedInAt'] ??
        json['checkinTime'] ??
        json['checkin_time'] ??
        dataMap?['checkedInAt'] ??
        dataMap?['checkinTime'] ??
        dataMap?['checkin_time'];

    return CheckInResponse(
      success: statusCode == 200 && json['success'] == true,
      message: _cleanText(json['message']) ?? 'No response message provided',
      attendeeName: _cleanText(attendee),
      eventTitle: _cleanText(event),
      eventId: _cleanText(evId),
      eventDate: _cleanText(evDate),
      checkedInAt: _cleanText(checkIn),
      statusCode: statusCode,
    );
  }

  bool get isVerified => statusCode == 200 && success;
  bool get isAlreadyCheckedIn => statusCode == 409;
  bool get isInvalidTicket => statusCode == 404;
  bool get isMethodNotAllowed => statusCode == 405;
  bool get isServerError => statusCode == 500;
  bool get isBadRequest => statusCode == 400;
}
