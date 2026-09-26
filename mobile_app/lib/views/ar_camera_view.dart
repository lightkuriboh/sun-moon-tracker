import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/ephemeris_models.dart';

class ARCameraView extends StatefulWidget {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final MoonPhaseData moonPhase;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final String currentTimeStr;
  final int currentMinuteOfDay;
  final bool showSun;
  final bool showMoon;
  final bool showGrid;
  final ValueChanged<bool>? onToggleSun;
  final ValueChanged<bool>? onToggleMoon;

  const ARCameraView({
    super.key,
    required this.sunPosition,
    required this.moonPosition,
    required this.moonPhase,
    required this.sunTrajectory,
    required this.moonTrajectory,
    required this.currentTimeStr,
    required this.currentMinuteOfDay,
    this.showSun = true,
    this.showMoon = true,
    this.showGrid = true,
    this.onToggleSun,
    this.onToggleMoon,
  });

  @override
  State<ARCameraView> createState() => _ARCameraViewState();
}

class _ARCameraViewState extends State<ARCameraView> {
  CameraController? _cameraController;
  bool _isCameraReady = false;

  // Orientation — smoothed display values
  double _heading = 180.0; // 0 = N, 90 = E, 180 = S, 270 = W
  double _pitch = 10.0;    // 0 = horizon, 90 = zenith, -90 = nadir
  double _roll = 0.0;
  bool _isDragging = false;

  // Low-pass filter: keep track of whether the first sensor reading has been
  // applied so we snap to the true value immediately instead of lerping from
  // the arbitrary default.
  bool _headingInitialized = false;
  bool _pitchRollInitialized = false;

  // Smoothing coefficient: 0 = frozen, 1 = no smoothing.
  // 0.15 gives a comfortable lag without visible lag on fast pans.
  static const double _kAlpha = 0.15;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initSensors();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;

      // Select back camera
      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _cameraController!.initialize();
      if (mounted) {
        setState(() {
          _isCameraReady = true;
        });
      }
    } catch (e) {
      // Graceful fallback to virtual sky dome
      _isCameraReady = false;
    }
  }

  void _initSensors() {
    // ── Compass ──────────────────────────────────────────────────────────────
    // Apply a low-pass filter with angle-unwrapping so we never interpolate
    // the wrong way around the 0°/360° seam (e.g. 359° → 1° should move +2°,
    // not spin −358°).
    FlutterCompass.events?.listen((CompassEvent event) {
      if (!_isDragging && event.heading != null && mounted) {
        final raw = (event.heading! + 360) % 360;
        setState(() {
          if (!_headingInitialized) {
            // Snap immediately on the very first reading so the overlay
            // doesn't slide in from the default 180° south.
            _heading = raw;
            _headingInitialized = true;
          } else {
            // Unwrap the delta so we always take the short arc.
            double delta = raw - _heading;
            if (delta > 180) delta -= 360;
            if (delta < -180) delta += 360;
            _heading = (_heading + delta * _kAlpha + 360) % 360;
          }
        });
      }
    });

    // ── Accelerometer for pitch / roll ───────────────────────────────────────
    // The raw accelerometer stream includes both gravity AND linear hand
    // motion.  A low-pass filter (alpha ≈ 0.15) attenuates the motion
    // transients while tracking slow tilts accurately.
    accelerometerEventStream().listen((AccelerometerEvent event) {
      if (!_isDragging && mounted) {
        // Normalised gravity vector magnitude (avoids division by zero)
        final mag = math.sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        );
        if (mag < 0.5) return; // ignore near-zero (free-fall / violent shaking)

        // Pitch (elevation above horizon):
        //   In portrait mode with screen facing the user the camera points away
        //   from the user.  Gravity is mostly on the -Y axis when the phone is
        //   upright (horizon view).  Tilting the top of the phone toward zenith
        //   shifts gravity onto the -Z axis (toward the back of the phone).
        //   Using the Z-component projection gives a stable 0° at the horizon.
        final rawPitch =
            (math.asin((-event.z / mag).clamp(-1.0, 1.0)) * 180.0 / math.pi)
                .clamp(-85.0, 85.0);

        // Roll (rotation around the camera optical axis):
        //   atan2(x, y) gives 0° when the phone is upright in portrait,
        //   positive values when tilted clockwise (right edge down).
        final rawRoll =
            (math.atan2(event.x, event.y) * 180.0 / math.pi).clamp(-90.0, 90.0);

        setState(() {
          if (!_pitchRollInitialized) {
            _pitch = rawPitch;
            _roll = rawRoll;
            _pitchRollInitialized = true;
          } else {
            _pitch += (rawPitch - _pitch) * _kAlpha;
            _roll += (rawRoll - _roll) * _kAlpha;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (_) => _isDragging = true,
      onPanUpdate: (details) {
        setState(() {
          _heading = (_heading - details.delta.dx * 0.25 + 360) % 360;
          _pitch = (_pitch + details.delta.dy * 0.25).clamp(-85.0, 85.0);
        });
      },
      onPanEnd: (_) => _isDragging = false,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Camera or Simulated Sky
          if (_isCameraReady && _cameraController != null)
            CameraPreview(_cameraController!)
          else
            _buildSimulatedSky(),

          // 2. AR Celestial CustomPainter
          CustomPaint(
            painter: AROverlayPainter(
              heading: _heading,
              pitch: _pitch,
              roll: _roll,
              sunPosition: widget.sunPosition,
              moonPosition: widget.moonPosition,
              moonPhase: widget.moonPhase,
              sunTrajectory: widget.sunTrajectory,
              moonTrajectory: widget.moonTrajectory,
              currentTimeStr: widget.currentTimeStr,
              currentMinuteOfDay: widget.currentMinuteOfDay,
              showSun: widget.showSun,
              showMoon: widget.showMoon,
              showGrid: widget.showGrid,
            ),
          ),

          // 3. Floating Quick-Filter Chips in AR HUD
          Positioned(
            top: 16,
            right: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildARFilterChip(
                  label: "☀️ Sun",
                  active: widget.showSun,
                  activeColor: const Color(0xFFFFB703),
                  onTap: () {
                    widget.onToggleSun?.call(!widget.showSun);
                  },
                ),
                const SizedBox(width: 8),
                _buildARFilterChip(
                  label: "🌙 Moon",
                  active: widget.showMoon,
                  activeColor: const Color(0xFF38BDF8),
                  onTap: () {
                    widget.onToggleMoon?.call(!widget.showMoon);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildARFilterChip({
    required String label,
    required bool active,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? activeColor.withValues(alpha: 0.25) : const Color(0x990F172A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? activeColor : Colors.white24,
            width: active ? 1.5 : 1.0,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : Colors.white60,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildSimulatedSky() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF040711),
            Color(0xFF0a1428),
            Color(0xFF122344),
            Color(0xFF050b14),
          ],
        ),
      ),
    );
  }
}

class AROverlayPainter extends CustomPainter {
  final double heading;
  final double pitch;
  final double roll;
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final MoonPhaseData moonPhase;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final String currentTimeStr;
  final int currentMinuteOfDay;
  final bool showSun;
  final bool showMoon;
  final bool showGrid;

  static const double fovH = 65.0; // Horizontal field of view in degrees

  AROverlayPainter({
    required this.heading,
    required this.pitch,
    required this.roll,
    required this.sunPosition,
    required this.moonPosition,
    required this.moonPhase,
    required this.sunTrajectory,
    required this.moonTrajectory,
    required this.currentTimeStr,
    required this.currentMinuteOfDay,
    required this.showSun,
    required this.showMoon,
    required this.showGrid,
  });

  Offset? _project(double az, double alt, Size size) {
    double dAz = az - heading;
    while (dAz > 180) {
      dAz -= 360;
    }
    while (dAz < -180) {
      dAz += 360;
    }

    final dAlt = alt - pitch;
    if (dAz.abs() > 95 || dAlt.abs() > 85) return null;

    final fovHRad = fovH * math.pi / 180.0;
    final fovVRad = fovHRad * (size.height / size.width);

    final dAzRad = dAz * math.pi / 180.0;
    final dAltRad = dAlt * math.pi / 180.0;

    final xNorm = math.tan(dAzRad) / math.tan(fovHRad / 2.0);
    final yNorm = math.tan(dAltRad) / math.tan(fovVRad / 2.0);

    return Offset(
      (size.width / 2) + xNorm * (size.width / 2),
      (size.height / 2) - yNorm * (size.height / 2),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (showGrid) {
      _drawHorizonAndPitch(canvas, size);
      _drawCompassTape(canvas, size);
    }

    if (showSun && sunTrajectory.isNotEmpty) {
      _drawTrajectory(canvas, size, sunTrajectory, const Color(0xFFFFB703), true);
      _drawCurrentTimeMarker(canvas, size, sunTrajectory, const Color(0xFFFFB703));
    }

    if (showMoon && moonTrajectory.isNotEmpty) {
      _drawTrajectory(canvas, size, moonTrajectory, const Color(0xFF38BDF8), false);
      _drawCurrentTimeMarker(canvas, size, moonTrajectory, const Color(0xFF38BDF8));
    }

    if (showSun) {
      _drawSun(canvas, size);
    }

    if (showMoon) {
      _drawMoon(canvas, size);
    }

    _drawReticle(canvas, size);
  }

  void _drawHorizonAndPitch(Canvas canvas, Size size) {
    final horizonPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final ptL = _project((heading - fovH / 2 + 360) % 360, 0, size);
    final ptR = _project((heading + fovH / 2 + 360) % 360, 0, size);

    if (ptL != null && ptR != null) {
      canvas.drawLine(ptL, ptR, horizonPaint);
    }
  }

  void _drawCompassTape(Canvas canvas, Size size) {
    final cardinals = [
      {'l': 'N', 'a': 0.0, 'c': const Color(0xFFF43F5E)},
      {'l': 'NE', 'a': 45.0, 'c': Colors.white70},
      {'l': 'E', 'a': 90.0, 'c': const Color(0xFF38BDF8)},
      {'l': 'SE', 'a': 135.0, 'c': Colors.white70},
      {'l': 'S', 'a': 180.0, 'c': const Color(0xFFFFB703)},
      {'l': 'SW', 'a': 225.0, 'c': Colors.white70},
      {'l': 'W', 'a': 270.0, 'c': const Color(0xFF38BDF8)},
      {'l': 'NW', 'a': 315.0, 'c': Colors.white70},
    ];

    for (final cd in cardinals) {
      final p = _project(cd['a'] as double, pitch, size);
      if (p != null) {
        final tp = TextPainter(
          text: TextSpan(
            text: cd['l'] as String,
            style: TextStyle(
              color: cd['c'] as Color,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(p.dx - tp.width / 2, 28));
      }
    }
  }

  void _drawTrajectory(Canvas canvas, Size size, List<TrajectoryPointData> pts, Color color, bool isSun) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = isSun ? 3.0 : 2.0
      ..style = PaintingStyle.stroke;

    final path = Path();
    bool started = false;

    for (final pt in pts) {
      final p = _project(pt.azimuth, pt.altitude, size);
      if (p != null) {
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      } else {
        started = false;
      }
    }

    canvas.drawPath(path, paint);

    // Hourly labels
    for (final pt in pts) {
      if (pt.minute == 0 && pt.hour % 2 == 0) {
        final p = _project(pt.azimuth, pt.altitude, size);
        if (p != null) {
          canvas.drawCircle(p, 3.5, Paint()..color = color);

          final tp = TextPainter(
            text: TextSpan(
              text: pt.timeStr,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();

          final rect = Rect.fromCenter(
            center: Offset(p.dx, p.dy - 14),
            width: tp.width + 6,
            height: tp.height + 4,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(4)),
            Paint()..color = const Color(0xDD0F172A),
          );
          tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - 14 - tp.height / 2));
        }
      }
    }
  }

  void _drawCurrentTimeMarker(
    Canvas canvas,
    Size size,
    List<TrajectoryPointData> pts,
    Color color,
  ) {
    if (pts.isEmpty) return;

    // Find the trajectory point closest to the current selected time
    TrajectoryPointData? closest;
    int minDiff = 999999;
    for (final pt in pts) {
      final diff = ((pt.hour * 60 + pt.minute) - currentMinuteOfDay).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closest = pt;
      }
    }
    if (closest == null) return;

    final p = _project(closest.azimuth, closest.altitude, size);
    if (p == null) return;

    // Outer white ring
    canvas.drawCircle(
      p,
      10,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    // Filled inner dot in trajectory colour
    canvas.drawCircle(
      p,
      6,
      Paint()..color = color,
    );

    // "NOW" label
    final h = currentMinuteOfDay ~/ 60;
    final min = currentMinuteOfDay % 60;
    final label = '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final rect = Rect.fromCenter(
      center: Offset(p.dx, p.dy - 20),
      width: tp.width + 8,
      height: tp.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = const Color(0xDD0F172A),
    );
    tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - 20 - tp.height / 2));
  }

  void _drawSun(Canvas canvas, Size size) {
    final p = _project(sunPosition.azimuth, sunPosition.altitude, size);
    if (p == null) return;

    // Corona glow
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFB703).withValues(alpha: 0.8),
          const Color(0xFFFB8500).withValues(alpha: 0.2),
          const Color(0x00000000),
        ],
      ).createShader(Rect.fromCircle(center: p, radius: 45));
    canvas.drawCircle(p, 45, glowPaint);

    // Sun disc
    final discPaint = Paint()..color = const Color(0xFFFFB703);
    canvas.drawCircle(p, 18, discPaint);
    canvas.drawCircle(p, 18, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2);

    // Sun label badge
    final label = "☀️ Sun $currentTimeStr | Alt ${sunPosition.altitude.round()}°";
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final badgeRect = Rect.fromCenter(
      center: Offset(p.dx, p.dy + 32),
      width: tp.width + 12,
      height: 18,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(6)),
      Paint()..color = const Color(0xEE0F172A),
    );
    tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + 32 - tp.height / 2));
  }

  void _drawMoon(Canvas canvas, Size size) {
    final p = _project(moonPosition.azimuth, moonPosition.altitude, size);
    if (p == null) return;

    // Moon aura
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF38BDF8).withValues(alpha: 0.6),
          const Color(0x00000000),
        ],
      ).createShader(Rect.fromCircle(center: p, radius: 35));
    canvas.drawCircle(p, 35, glowPaint);

    // Moon disc
    final discPaint = Paint()..color = const Color(0xFFE2E8F0);
    canvas.drawCircle(p, 16, discPaint);

    // Moon label badge
    final label = "🌙 ${moonPhase.name} ${moonPhase.illuminationPercent}% | Alt ${moonPosition.altitude.round()}°";
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final badgeRect = Rect.fromCenter(
      center: Offset(p.dx, p.dy + 30),
      width: tp.width + 12,
      height: 18,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(6)),
      Paint()..color = const Color(0xEE0F172A),
    );
    tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + 30 - tp.height / 2));
  }

  void _drawReticle(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = Colors.white30
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, 12, paint);
    canvas.drawLine(Offset(center.dx - 18, center.dy), Offset(center.dx - 24, center.dy), paint);
    canvas.drawLine(Offset(center.dx + 18, center.dy), Offset(center.dx + 24, center.dy), paint);
    canvas.drawLine(Offset(center.dx, center.dy - 18), Offset(center.dx, center.dy - 24), paint);
    canvas.drawLine(Offset(center.dx, center.dy + 18), Offset(center.dx, center.dy + 24), paint);
  }

  @override
  bool shouldRepaint(covariant AROverlayPainter oldDelegate) {
    return oldDelegate.heading != heading ||
        oldDelegate.pitch != pitch ||
        oldDelegate.roll != roll ||
        oldDelegate.showSun != showSun ||
        oldDelegate.showMoon != showMoon ||
        oldDelegate.currentMinuteOfDay != currentMinuteOfDay ||
        oldDelegate.currentTimeStr != currentTimeStr ||
        oldDelegate.sunPosition.azimuth != sunPosition.azimuth ||
        oldDelegate.sunPosition.altitude != sunPosition.altitude ||
        oldDelegate.moonPosition.azimuth != moonPosition.azimuth ||
        oldDelegate.moonPosition.altitude != moonPosition.altitude;
  }
}
