import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/checkin_response.dart';

class CheckInResultSheet extends StatelessWidget {
  final CheckInResponse response;
  final String registrationId;
  final VoidCallback onDismiss;
  final VoidCallback? onRetry;

  const CheckInResultSheet({
    super.key,
    required this.response,
    required this.registrationId,
    required this.onDismiss,
    this.onRetry,
  });

  static Future<bool?> show({
    required BuildContext context,
    required CheckInResponse response,
    required String registrationId,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => CheckInResultSheet(
        response: response,
        registrationId: registrationId,
        onDismiss: () => Navigator.of(ctx).pop(false),
        onRetry: () => Navigator.of(ctx).pop(true),
      ),
    );
  }

  String _getInitials(String? name) {
    if (name == null || name.trim().isEmpty) return '?';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0][0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final Color primaryColor;
    final Color bgColor;
    final Color borderColor;
    final IconData icon;
    final String title;
    final String statusBadge;
    final String subMessage;

    switch (response.statusCode) {
      case 200 when response.isVerified:
        primaryColor = const Color(0xFF059669); // Emerald
        bgColor = const Color(0xFFECFDF5);
        borderColor = const Color(0xFFA7F3D0);
        icon = Icons.check_circle_rounded;
        title = 'Entry Approved';
        statusBadge = 'VERIFIED ATTENDEE';
        subMessage = response.message.isNotEmpty
            ? response.message
            : 'Ticket is valid and check-in has been recorded.';
        break;
      case 409:
        primaryColor = const Color(0xFFD97706); // Amber
        bgColor = const Color(0xFFFFFBEB);
        borderColor = const Color(0xFFFDE68A);
        icon = Icons.warning_amber_rounded;
        title = 'Already Checked In';
        statusBadge = 'DUPLICATE TICKET';
        subMessage = response.message.isNotEmpty
            ? response.message
            : 'This ticket was already scanned previously.';
        break;
      case 404:
        primaryColor = const Color(0xFFDC2626); // Red
        bgColor = const Color(0xFFFEF2F2);
        borderColor = const Color(0xFFFECDD3);
        icon = Icons.cancel_rounded;
        title = 'Invalid Ticket';
        statusBadge = 'RECORD NOT FOUND';
        subMessage = response.message.isNotEmpty
            ? response.message
            : 'No matching attendee found in the registration database.';
        break;
      case 400:
        primaryColor = const Color(0xFF7C3AED); // Purple
        bgColor = const Color(0xFFF5F3FF);
        borderColor = const Color(0xFFDDD6FE);
        icon = Icons.info_rounded;
        title = 'Incomplete Request';
        statusBadge = 'BAD REQUEST (400)';
        subMessage = response.message;
        break;
      case 405:
        primaryColor = const Color(0xFFE11D48);
        bgColor = const Color(0xFFFFF1F2);
        borderColor = const Color(0xFFFECDD3);
        icon = Icons.error_outline_rounded;
        title = 'Request Method Rejected';
        statusBadge = 'METHOD NOT ALLOWED (405)';
        subMessage = response.message;
        break;
      default:
        primaryColor = const Color(0xFFE11D48); // Rose
        bgColor = const Color(0xFFFFF1F2);
        borderColor = const Color(0xFFFECDD3);
        icon = Icons.error_outline_rounded;
        title = 'Check-in Not Confirmed';
        statusBadge = response.statusCode == 0
            ? 'CONNECTION OFFLINE'
            : 'HTTP ${response.statusCode}';
        subMessage = response.message;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 30,
            spreadRadius: 2,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Indicator
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Top Status Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: primaryColor, size: 36),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: primaryColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            statusBadge,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subMessage,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF475569),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Attendee & Event Info Card
            if (response.attendeeName != null ||
                response.eventTitle != null ||
                response.eventId != null ||
                response.eventDate != null)
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (response.attendeeName != null)
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  primaryColor,
                                  primaryColor.withValues(alpha: 0.8),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: Text(
                                _getInitials(response.attendeeName),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Attendee Name',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  response.attendeeName!,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    if (response.eventTitle != null) ...[
                      if (response.attendeeName != null)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(color: Color(0xFFE2E8F0)),
                        ),
                      _buildDetailItem(
                        icon: Icons.confirmation_number_rounded,
                        label: 'Event Title',
                        value: response.eventTitle!,
                        color: const Color(0xFF2563EB),
                      ),
                    ],
                    if (response.eventId != null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(color: Color(0xFFE2E8F0)),
                      ),
                      _buildDetailItem(
                        icon: Icons.tag_rounded,
                        label: 'Event ID',
                        value: response.eventId!,
                        color: const Color(0xFF7C3AED),
                      ),
                    ],
                    if (response.eventDate != null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(color: Color(0xFFE2E8F0)),
                      ),
                      _buildDetailItem(
                        icon: Icons.calendar_today_rounded,
                        label: 'Event Date',
                        value: response.eventDate!,
                        color: const Color(0xFF0D9488),
                      ),
                    ],
                    if (response.checkedInAt != null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(color: Color(0xFFE2E8F0)),
                      ),
                      _buildDetailItem(
                        icon: Icons.schedule_rounded,
                        label: response.isAlreadyCheckedIn
                            ? 'Original Check-in Time'
                            : 'Check-in Recorded At',
                        value: response.checkedInAt!,
                        color: const Color(0xFFD97706),
                      ),
                    ],
                  ],
                ),
              ),

            const SizedBox(height: 12),

            // Registration ID chip with Copy Action
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.fingerprint_rounded,
                    size: 16,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ID: $registrationId',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: Color(0xFF475569),
                        letterSpacing: 0.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: 'Copy ID',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: registrationId));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Registration ID copied to clipboard'),
                          duration: Duration(seconds: 1),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Actions (Retry on Error / Next Scan)
            if (response.statusCode == 0 && onRetry != null) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry Verification'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: BorderSide(color: primaryColor),
                        foregroundColor: primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: onRetry,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onDismiss,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF64748B),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            ] else
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: onDismiss,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.qr_code_scanner_rounded, size: 20),
                      SizedBox(width: 10),
                      Text(
                        'Scan Next Ticket',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailItem({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
