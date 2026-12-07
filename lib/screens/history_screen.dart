import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/scan_history_item.dart';
import '../services/checkin_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.isActive = true});
  final bool isActive;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final CheckInService _service = CheckInService();
  List<ScanHistoryItem> _history = [];
  bool _isLoading = true;
  String? _loadError;
  String? _syncWarning;
  int _loadGeneration = 0;

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _loadHistory();
  }

  String _searchQuery = '';
  String _selectedFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final generation = ++_loadGeneration;
    if (_history.isEmpty) {
      setState(() => _isLoading = true);
    }
    try {
      final list = await _service.fetchScanLogs();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _history = list;
        _loadError = null;
        _syncWarning = null;
      });
    } catch (error, stackTrace) {
      debugPrint('Failed to load server logs: $error\n$stackTrace');
      final localHistory = await _service.getHistory();
      if (!mounted || generation != _loadGeneration) return;
      if (localHistory.isNotEmpty) {
        setState(() {
          _history = localHistory;
          _loadError = null;
          _syncWarning =
              'Could not load server logs ($error). Showing local device logs.';
        });
      } else {
        setState(() {
          _history = [];
          _syncWarning = null;
          _loadError =
              'Server logs could not be loaded.\n$error';
        });
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _copyFullReport() async {
    if (_history.isEmpty) return;

    final verifiedCount = _history.where((i) => i.isVerified).length;
    final duplicateCount = _history.where((i) => i.statusCode == 409).length;
    final failedCount = _history
        .where((i) => !i.isVerified && i.statusCode != 409)
        .length;

    final buffer = StringBuffer();
    buffer.writeln('=== EVENT CHECK-IN ATTENDANCE REPORT ===');
    buffer.writeln(
      'Source: server logs, latest 500 records (not all-time totals).',
    );
    buffer.writeln(
      'Generated: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}',
    );
    buffer.writeln('Total Scans: ${_history.length}');
    buffer.writeln('Verified Entries: $verifiedCount');
    buffer.writeln('Duplicate Attempts: $duplicateCount');
    buffer.writeln('Failed / Invalid: $failedCount');
    buffer.writeln('----------------------------------------');

    for (int i = 0; i < _history.length; i++) {
      final item = _history[i];
      final status = item.isVerified
          ? '[VERIFIED]'
          : item.statusCode == 409
          ? '[DUPLICATE]'
          : '[FAILED (${item.statusCode})]';
      final evInfo = [
        if (item.eventTitle != null) 'Event: ${item.eventTitle}',
        if (item.eventId != null) 'EventID: ${item.eventId}',
        if (item.eventDate != null) 'Date: ${item.eventDate}',
      ].join(' | ');
      final evStr = evInfo.isNotEmpty ? ' | $evInfo' : '';
      buffer.writeln(
        '${i + 1}. $status ${item.attendeeName ?? "Unknown"} | ID: ${item.registrationId}$evStr | ${_formatDate(item.scannedAt)}',
      );
    }

    await Clipboard.setData(ClipboardData(text: buffer.toString()));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.copy_all_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('Full attendance report copied to clipboard!'),
            ],
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  void _showItemDetailModal(ScanHistoryItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: item.isVerified
                        ? const Color(0xFFECFDF5)
                        : item.statusCode == 409
                        ? const Color(0xFFFFFBEB)
                        : const Color(0xFFFEF2F2),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    item.isVerified
                        ? Icons.check_circle_rounded
                        : item.statusCode == 409
                        ? Icons.warning_amber_rounded
                        : Icons.cancel_rounded,
                    color: item.isVerified
                        ? const Color(0xFF059669)
                        : item.statusCode == 409
                        ? const Color(0xFFD97706)
                        : const Color(0xFFDC2626),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.attendeeName ?? 'Unknown / Not Verified',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        item.message,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildModalRow(
                    'Registration ID',
                    item.registrationId,
                    isMonospace: true,
                  ),
                  if (item.eventTitle != null) ...[
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildModalRow('Event Title', item.eventTitle!),
                  ],
                  if (item.eventId != null) ...[
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildModalRow('Event ID', item.eventId!),
                  ],
                  if (item.eventDate != null) ...[
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildModalRow('Event Date', item.eventDate!),
                  ],
                  if (item.checkedInAt != null) ...[
                    const Divider(height: 16, color: Color(0xFFE2E8F0)),
                    _buildModalRow('Checked In At', item.checkedInAt!),
                  ],
                  const Divider(height: 16, color: Color(0xFFE2E8F0)),
                  _buildModalRow('Scanned At', _formatDate(item.scannedAt)),
                ],
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy Registration UUID'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4F46E5),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: item.registrationId));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Registration UUID copied!'),
                    duration: Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModalRow(
    String label,
    String value, {
    bool isMonospace = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF0F172A),
              fontFamily: isMonospace ? 'monospace' : null,
            ),
          ),
        ),
      ],
    );
  }

  String _formatDate(String isoString) {
    try {
      final dt = DateTime.parse(isoString);
      return DateFormat('hh:mm a, dd MMM').format(dt);
    } catch (_) {
      return isoString;
    }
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
    final verifiedCount = _history.where((i) => i.isVerified).length;
    final duplicateCount = _history.where((i) => i.statusCode == 409).length;
    final failedCount = _history
        .where((i) => !i.isVerified && i.statusCode != 409)
        .length;

    final filtered = _history.where((item) {
      if (_selectedFilter == 'VERIFIED' && !item.isVerified) return false;
      if (_selectedFilter == 'DUPLICATE' && item.statusCode != 409) {
        return false;
      }
      if (_selectedFilter == 'FAILED' &&
          (item.isVerified || item.statusCode == 409)) {
        return false;
      }

      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = (item.attendeeName ?? '').toLowerCase();
      final event = (item.eventTitle ?? '').toLowerCase();
      final eventId = (item.eventId ?? '').toLowerCase();
      final eventDate = (item.eventDate ?? '').toLowerCase();
      final regId = item.registrationId.toLowerCase();
      return name.contains(q) ||
          event.contains(q) ||
          eventId.contains(q) ||
          eventDate.contains(q) ||
          regId.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Gate Entry Logs',
          style: TextStyle(
            color: Color(0xFF0F172A),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        actions: [
          if (_history.isNotEmpty) ...[
            IconButton(
              icon: const Icon(Icons.share_outlined, color: Color(0xFF4F46E5)),
              tooltip: 'Copy Attendance Report',
              onPressed: _copyFullReport,
            ),
          ],
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF64748B)),
            tooltip: 'Refresh',
            onPressed: _loadHistory,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF4F46E5)),
            )
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _loadHistory,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              color: const Color(0xFF4F46E5),
              onRefresh: _loadHistory,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Text(
                      _syncWarning ??
                          'Server logs · Latest 500 · All events · Counts and search apply to loaded records',
                      style: TextStyle(
                        fontSize: 11,
                        color: _syncWarning != null
                            ? const Color(0xFFD97706)
                            : const Color(0xFF64748B),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  // KPI Metric Summary
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 12.0,
                    ),
                    child: Row(
                      children: [
                        _buildMetricCard(
                          label: 'Total Scans',
                          value: '${_history.length}',
                          color: const Color(0xFF4F46E5), // Indigo
                          bgColor: const Color(0xFFEEF2FF),
                          icon: Icons.qr_code_scanner_rounded,
                        ),
                        const SizedBox(width: 8),
                        _buildMetricCard(
                          label: 'Verified',
                          value: '$verifiedCount',
                          color: const Color(0xFF059669), // Emerald
                          bgColor: const Color(0xFFECFDF5),
                          icon: Icons.check_circle_rounded,
                        ),
                        const SizedBox(width: 8),
                        _buildMetricCard(
                          label: 'Duplicates',
                          value: '$duplicateCount',
                          color: const Color(0xFFD97706), // Amber
                          bgColor: const Color(0xFFFFFBEB),
                          icon: Icons.warning_amber_rounded,
                        ),
                        const SizedBox(width: 8),
                        _buildMetricCard(
                          label: 'Failed',
                          value: '$failedCount',
                          color: const Color(0xFFDC2626), // Red
                          bgColor: const Color(0xFFFEF2F2),
                          icon: Icons.cancel_rounded,
                        ),
                      ],
                    ),
                  ),

                  // Search Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: TextField(
                        style: const TextStyle(color: Color(0xFF0F172A)),
                        decoration: InputDecoration(
                          hintText: 'Search attendee name, event or ID...',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 13,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF64748B),
                            size: 20,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 16,
                          ),
                        ),
                        onChanged: (val) {
                          setState(() {
                            _searchQuery = val;
                          });
                        },
                      ),
                    ),
                  ),

                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 12.0,
                    ),
                    child: Row(
                      children: [
                        _buildFilterChip('ALL', 'All (${_history.length})'),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'VERIFIED',
                          'Verified ($verifiedCount)',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'DUPLICATE',
                          'Duplicates ($duplicateCount)',
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip('FAILED', 'Failed ($failedCount)'),
                      ],
                    ),
                  ),

                  // List
                  Expanded(
                    child: filtered.isEmpty
                        ? LayoutBuilder(
                            builder: (context, constraints) =>
                                SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: constraints.maxHeight,
                                    ),
                                    child: Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(20),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFF1F5F9),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.receipt_long_rounded,
                                              size: 44,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Text(
                                            _history.isEmpty
                                                ? 'No tickets scanned yet'
                                                : 'No records matching search',
                                            style: const TextStyle(
                                              color: Color(0xFF64748B),
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 4,
                            ),
                            itemCount: filtered.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return _buildHistoryCard(item);
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSelected = _selectedFilter == key;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = key),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF4F46E5) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF4F46E5)
                : const Color(0xFFE2E8F0),
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : const Color(0xFF64748B),
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String label,
    required String value,
    required Color color,
    required Color bgColor,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: bgColor, shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryCard(ScanHistoryItem item) {
    final Color statusColor;
    final Color bgColor;
    final String badgeText;

    switch (item.statusCode) {
      case 200 when item.isVerified:
        statusColor = const Color(0xFF059669);
        bgColor = const Color(0xFFECFDF5);
        badgeText = 'VERIFIED';
        break;
      case 409:
        statusColor = const Color(0xFFD97706);
        bgColor = const Color(0xFFFFFBEB);
        badgeText = 'DUPLICATE';
        break;
      case 404:
        statusColor = const Color(0xFFDC2626);
        bgColor = const Color(0xFFFEF2F2);
        badgeText = 'INVALID';
        break;
      default:
        statusColor = const Color(0xFFE11D48);
        bgColor = const Color(0xFFFFF1F2);
        badgeText = 'ERROR';
    }

    return InkWell(
      onTap: () => _showItemDetailModal(item),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Row(
            children: [
              // Monogram Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                ),
                child: Center(
                  child: Text(
                    _getInitials(item.attendeeName),
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Attendee & Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            item.attendeeName ?? 'Unknown / Not Verified',
                            style: const TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: bgColor,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (item.message.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        item.message,
                        style: const TextStyle(
                          color: Color(0xFF475569),
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (item.eventTitle != null ||
                        item.eventId != null ||
                        item.eventDate != null) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.eventTitle != null)
                            Text(
                              item.eventTitle!,
                              style: const TextStyle(
                                color: Color(0xFF475569),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (item.eventId != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3E8FF),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '#${item.eventId}',
                                style: const TextStyle(
                                  color: Color(0xFF7E22CE),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (item.eventDate != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0FDFA),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                item.eventDate!,
                                style: const TextStyle(
                                  color: Color(0xFF0F766E),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: Color(0xFF94A3B8),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatDate(item.scannedAt),
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                          ),
                        ),
                        if (item.registrationId.isNotEmpty) ...[
                          const Text(
                            ' · ',
                            style: TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              item.registrationId,
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 10,
                                fontFamily: 'monospace',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
