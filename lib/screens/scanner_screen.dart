import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/checkin_service.dart';
import '../widgets/checkin_result_sheet.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static MobileScannerController _newController() => MobileScannerController(
    autoStart: false,
    detectionSpeed: DetectionSpeed.normal,
    detectionTimeoutMs: 500,
    facing: CameraFacing.back,
  );
  MobileScannerController _scannerController = _newController();
  bool _rebuildingCamera = false;
  final CheckInService _checkInService = CheckInService();
  bool _isProcessing = false;
  // Keep the scan lock while displaying a result, but show the spinner only
  // while waiting for the server. These are separate states.
  bool _isVerifying = false;
  DateTime _nextScanAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _sessionVerifiedCount = 0;
  late AnimationController _laserAnimController;
  bool _isStartingCamera = false;
  Future<void> _cameraOperation = Future<void>.value();

  bool get _shouldRunCamera {
    final state = WidgetsBinding.instance.lifecycleState;
    final isResumed = state == null || state == AppLifecycleState.resumed;
    return mounted && widget.isActive && isResumed;
  }

  void _syncCamera({bool restart = false}) {
    if (_rebuildingCamera) return;
    // Serialize operations so permission prompts and fast tab changes cannot
    // start a second camera session while the first one is still stopping.
    _cameraOperation = _cameraOperation.then((_) async {
      if (!mounted) return;
      try {
        if (restart ||
            (_shouldRunCamera && _scannerController.value.error != null)) {
          // Detach preview/listeners before disposing the failed controller.
          // stop() alone is a no-op after some initialization failures in 5.x.
          setState(() => _rebuildingCamera = true);
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          await _scannerController.dispose();
          if (!mounted) return;
          setState(() {
            _scannerController = _newController();
            _rebuildingCamera = false;
          });
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
        }
        if (!_shouldRunCamera) {
          if (_scannerController.value.isRunning) {
            await _scannerController.stop();
          }
        } else if (!_scannerController.value.isRunning && !_isStartingCamera) {
          _isStartingCamera = true;
          try {
            await _scannerController.start();
          } catch (e) {
            if (!e.toString().toLowerCase().contains('already started')) {
              debugPrint('Camera start error: $e');
            }
          } finally {
            _isStartingCamera = false;
          }
        }
      } catch (error) {
        _isStartingCamera = false;
        debugPrint('Camera lifecycle error: $error');
        if (mounted && _rebuildingCamera) {
          setState(() => _rebuildingCamera = false);
        }
      }
    });
  }

  void _switchCamera() {
    if (_rebuildingCamera) return;
    _cameraOperation = _cameraOperation.then((_) async {
      if (!_shouldRunCamera || !_scannerController.value.isRunning) return;
      try {
        await _scannerController.switchCamera();
      } catch (error) {
        debugPrint('Camera switch failed: $error');
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncCamera();
  }

  @override
  void didUpdateWidget(covariant ScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) _syncCamera();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncCamera());
    _laserAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
    _refreshVerifiedCount();
  }

  Future<void> _refreshVerifiedCount() async {
    final count = await _checkInService.getVerifiedCount();
    if (mounted) {
      setState(() {
        _sessionVerifiedCount = count;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _laserAnimController.dispose();
    _cameraOperation.then((_) => _scannerController.dispose());
    super.dispose();
  }

  Future<void> _handleCode(String rawCode) async {
    if (_isProcessing || !_shouldRunCamera) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      // Sound & Haptic Feedback
      if (_checkInService.isHapticEnabled) {
        HapticFeedback.heavyImpact();
      }
      if (_checkInService.isSoundEnabled) {
        SystemSound.play(SystemSoundType.click);
      }

      final regId = _checkInService.extractRegistrationId(rawCode);
      bool retry;
      do {
        setState(() => _isVerifying = true);
        final response = await _checkInService.verifyCheckIn(regId);
        if (!mounted) return;
        setState(() => _isVerifying = false);
        await _refreshVerifiedCount();
        if (!mounted) return;
        // Retry is handled after the sheet closes, within the same scan lock.
        retry =
            await CheckInResultSheet.show(
              context: context,
              response: response,
              registrationId: regId,
            ) ==
            true;
      } while (retry && _shouldRunCamera);
    } catch (error) {
      debugPrint('Scan processing failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Check-in could not be confirmed. Please scan again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        // Give staff time to move the previous ticket out of the frame.
        _nextScanAt = DateTime.now().add(const Duration(seconds: 2));
        setState(() {
          _isProcessing = false;
          _isVerifying = false;
        });
      }
    }
  }

  void _showManualInputDialog() {
    final textController = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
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
              const Row(
                children: [
                  Icon(
                    Icons.edit_note_rounded,
                    color: Color(0xFF4F46E5),
                    size: 26,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Manual Ticket Entry',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Type or paste the attendee Registration UUID:',
                style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: textController,
                autofocus: true,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  hintText: 'e.g. c276bc38-3486-4f4a-8106-...',
                  hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFF4F46E5),
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  final text = textController.text.trim();
                  if (text.isNotEmpty) {
                    Navigator.of(ctx).pop();
                    _handleCode(text);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: const Text(
                  'Verify & Check In',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_rebuildingCamera) {
      return const Scaffold(
        backgroundColor: Color(0xFF0F172A),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Live Camera Feed
          MobileScanner(
            controller: _scannerController,
            placeholderBuilder: (context, child) {
              return Container(
                color: const Color(0xFF0F172A),
                child: const Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFF4F46E5),
                    strokeWidth: 3,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, child) => const SizedBox.shrink(),
            onDetect: (capture) {
              if (_isProcessing ||
                  !_shouldRunCamera ||
                  DateTime.now().isBefore(_nextScanAt)) {
                return;
              }
              final barcodes = capture.barcodes;
              if (barcodes.isNotEmpty) {
                final code = barcodes.first.rawValue;
                if (code != null && code.isNotEmpty) {
                  _handleCode(code);
                }
              }
            },
          ),

          // High Contrast Laser & Frame
          AnimatedBuilder(
            animation: _laserAnimController,
            builder: (context, child) {
              return CustomPaint(
                size: Size.infinite,
                painter: _LightModernScannerPainter(
                  scanAreaSize: 270,
                  laserProgress: _laserAnimController.value,
                  isProcessing: _isProcessing,
                ),
              );
            },
          ),

          // Top Modern Frosted Glass Pill (White Glassmorphic)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    // Live Status Dot
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _isProcessing
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF10B981),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color:
                                (_isProcessing
                                        ? const Color(0xFFF59E0B)
                                        : const Color(0xFF10B981))
                                    .withValues(alpha: 0.6),
                            blurRadius: 6,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Gate Scanner',
                            style: TextStyle(
                              color: Color(0xFF0F172A),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFFA7F3D0),
                                  ),
                                ),
                                child: Text(
                                  '$_sessionVerifiedCount on this device',
                                  style: const TextStyle(
                                    color: Color(0xFF059669),
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Torch Button
                    ValueListenableBuilder(
                      valueListenable: _scannerController,
                      builder: (context, state, child) {
                        final isOn = state.torchState == TorchState.on;
                        return _buildCircleAction(
                          icon: isOn
                              ? Icons.flash_on_rounded
                              : Icons.flash_off_rounded,
                          isActive: isOn,
                          activeColor: const Color(0xFFF59E0B),
                          defaultColor: const Color(0xFF475569),
                          onTap: () => _scannerController.toggleTorch(),
                        );
                      },
                    ),
                    const SizedBox(width: 6),

                    // Camera Switch
                    _buildCircleAction(
                      icon: Icons.flip_camera_ios_rounded,
                      isActive: false,
                      defaultColor: const Color(0xFF475569),
                      onTap: _switchCamera,
                    ),
                    const SizedBox(width: 6),

                    // Manual Input Button
                    _buildCircleAction(
                      icon: Icons.keyboard_rounded,
                      isActive: false,
                      defaultColor: const Color(0xFF4F46E5),
                      onTap: _showManualInputDialog,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Instruction Pill
          Positioned(
            bottom: 32,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 18),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.center_focus_strong_rounded,
                    color: Color(0xFF4F46E5),
                    size: 20,
                  ),
                  SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Align Attendee QR Code in the frame',
                      style: TextStyle(
                        color: Color(0xFF0F172A),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Processing Loading Overlay
          ValueListenableBuilder(
            valueListenable: _scannerController,
            builder: (context, state, child) {
              final error = state.error;
              if (error == null) return const SizedBox.shrink();
              
              // Ignore benign 'already started' duplicate call error
              final isAlreadyStarted = error.toString().toLowerCase().contains('already started');
              if (isAlreadyStarted || state.isRunning) {
                return const SizedBox.shrink();
              }

              final permissionDenied =
                  error.errorCode == MobileScannerErrorCode.permissionDenied;
              return Positioned.fill(
                child: ColoredBox(
                  color: const Color(0xFF0F172A),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.no_photography_outlined,
                            color: Colors.white,
                            size: 48,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            permissionDenied
                                ? 'Camera permission required'
                                : 'Unable to open camera',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            permissionDenied
                                ? 'Allow Camera in phone Settings > Apps > Event Scanner > Permissions, then return here.'
                                : 'Close other camera apps, check that camera access is enabled on your phone, then retry.',
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: () => _syncCamera(restart: true),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry Camera'),
                          ),
                          TextButton(
                            onPressed: _showManualInputDialog,
                            child: const Text('Enter ticket manually'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (_isVerifying)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 24,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: CircularProgressIndicator(
                          color: Color(0xFF4F46E5),
                          strokeWidth: 3.5,
                        ),
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Verifying Ticket...',
                        style: TextStyle(
                          color: Color(0xFF0F172A),
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Checking database records',
                        style: TextStyle(
                          color: Color(0xFF64748B),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCircleAction({
    required IconData icon,
    required bool isActive,
    Color? activeColor,
    required Color defaultColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: isActive
              ? (activeColor ?? const Color(0xFF4F46E5)).withValues(alpha: 0.15)
              : const Color(0xFFF1F5F9),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          color: isActive
              ? (activeColor ?? const Color(0xFF4F46E5))
              : defaultColor,
          size: 20,
        ),
      ),
    );
  }
}

class _LightModernScannerPainter extends CustomPainter {
  final double scanAreaSize;
  final double laserProgress;
  final bool isProcessing;

  _LightModernScannerPainter({
    required this.scanAreaSize,
    required this.laserProgress,
    required this.isProcessing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final double left = (size.width - scanAreaSize) / 2;
    final double top = (size.height - scanAreaSize) / 2;
    final Rect scanRect = Rect.fromLTWH(left, top, scanAreaSize, scanAreaSize);

    // Dim Background mask
    final Path backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final Path scanAreaPath = Path()
      ..addRRect(RRect.fromRectAndRadius(scanRect, const Radius.circular(24)));
    final Path maskPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      scanAreaPath,
    );

    final Paint dimPaint = Paint()..color = Colors.black.withValues(alpha: 0.6);
    canvas.drawPath(maskPath, dimPaint);

    // Modern Viewfinder Frame Corners
    final Color frameColor = isProcessing
        ? const Color(0xFFF59E0B)
        : const Color(0xFF10B981);

    final Paint cornerPaint = Paint()
      ..color = frameColor
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const double cornerLength = 34.0;
    const double radius = 24.0;

    // Top-Left Corner
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.left, scanRect.top + cornerLength)
        ..lineTo(scanRect.left, scanRect.top + radius)
        ..arcToPoint(
          Offset(scanRect.left + radius, scanRect.top),
          radius: const Radius.circular(radius),
        )
        ..lineTo(scanRect.left + cornerLength, scanRect.top),
      cornerPaint,
    );

    // Top-Right Corner
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.right - cornerLength, scanRect.top)
        ..lineTo(scanRect.right - radius, scanRect.top)
        ..arcToPoint(
          Offset(scanRect.right, scanRect.top + radius),
          radius: const Radius.circular(radius),
        )
        ..lineTo(scanRect.right, scanRect.top + cornerLength),
      cornerPaint,
    );

    // Bottom-Left Corner
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.left, scanRect.bottom - cornerLength)
        ..lineTo(scanRect.left, scanRect.bottom - radius)
        ..arcToPoint(
          Offset(scanRect.left + radius, scanRect.bottom),
          radius: const Radius.circular(radius),
        )
        ..lineTo(scanRect.left + cornerLength, scanRect.bottom),
      cornerPaint,
    );

    // Bottom-Right Corner
    canvas.drawPath(
      Path()
        ..moveTo(scanRect.right - cornerLength, scanRect.bottom)
        ..lineTo(scanRect.right - radius, scanRect.bottom)
        ..arcToPoint(
          Offset(scanRect.right, scanRect.bottom - radius),
          radius: const Radius.circular(radius),
        )
        ..lineTo(scanRect.right, scanRect.bottom - cornerLength),
      cornerPaint,
    );

    // Animated Laser Beam
    if (!isProcessing) {
      final double laserY =
          scanRect.top + (scanRect.height - 8) * laserProgress;
      final Rect laserRect = Rect.fromLTWH(
        scanRect.left + 12,
        laserY,
        scanRect.width - 24,
        3,
      );

      final Paint laserGlowPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            frameColor.withValues(alpha: 0.8),
            Colors.white,
            frameColor.withValues(alpha: 0.8),
            Colors.transparent,
          ],
          stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
        ).createShader(laserRect);

      canvas.drawRRect(
        RRect.fromRectAndRadius(laserRect, const Radius.circular(2)),
        laserGlowPaint,
      );

      // Light beam shadow underneath laser
      final Rect laserTrailRect = Rect.fromLTWH(
        scanRect.left + 16,
        laserY - 18,
        scanRect.width - 32,
        20,
      );
      final Paint laserTrailPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            frameColor.withValues(alpha: 0.0),
            frameColor.withValues(alpha: 0.2),
          ],
        ).createShader(laserTrailRect);

      canvas.drawRect(laserTrailRect, laserTrailPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LightModernScannerPainter oldDelegate) => true;
}
