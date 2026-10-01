import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../models/ephemeris_models.dart';
import 'compass_3d_view.dart';

class ARCameraView extends StatefulWidget {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final MoonPhaseData moonPhase;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final String currentTimeStr;
  final int currentMinuteOfDay;
  final MilkyWayData? milkyWay;
  final List<ConstellationData>? constellations;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final bool showGrid;
  final ValueChanged<bool>? onToggleSun;
  final ValueChanged<bool>? onToggleMoon;
  final ValueChanged<bool>? onToggleMilkyWay;
  final ValueChanged<bool>? onToggleConstellations;
  final VoidCallback? onOpenConstellationPicker;

  const ARCameraView({
    super.key,
    required this.sunPosition,
    required this.moonPosition,
    required this.moonPhase,
    required this.sunTrajectory,
    required this.moonTrajectory,
    required this.currentTimeStr,
    this.currentMinuteOfDay = 720,
    this.milkyWay,
    this.constellations,
    this.showSun = true,
    this.showMoon = true,
    this.showMilkyWay = true,
    this.showConstellations = true,
    this.showGrid = true,
    this.onToggleSun,
    this.onToggleMoon,
    this.onToggleMilkyWay,
    this.onToggleConstellations,
    this.onOpenConstellationPicker,
  });

  @override
  State<ARCameraView> createState() => _ARCameraViewState();
}

class _ARCameraViewState extends State<ARCameraView> {
  CameraController? _cameraController;
  bool _isCameraReady = false;

  // Stream Subscriptions & Timers for cleanup and jitter prevention
  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _smoothTimer;

  // Target values from hardware sensors
  double _targetHeading = 180.0;
  double _targetPitch = 10.0;
  double _targetRoll = 0.0;

  // Filtered values (smoothed via low-pass EMA filter)
  double _heading = 180.0; // 0 = N, 90 = E, 180 = S, 270 = W
  double _pitch = 10.0;    // 0 = horizon, 90 = zenith, -90 = nadir
  double _roll = 0.0;
  bool _isDragging = false;
  bool _show3DCompass = true;
  bool _expand3DCompass = false;

  // Track whether initial sensor readings have arrived so we snap immediately
  // instead of lerping from the default values.
  bool _headingInitialized = false;
  bool _pitchRollInitialized = false;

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
    // 1. Compass listener (updates target heading without raw setState jitter)
    _compassSub = FlutterCompass.events?.listen((CompassEvent event) {
      if (!_isDragging && event.heading != null && mounted) {
        final raw = (event.heading! + 360.0) % 360.0;
        _targetHeading = raw;
        if (!_headingInitialized) {
          _heading = raw;
          _headingInitialized = true;
        }
      }
    });

    // 2. Accelerometer listener (stable elevation pitch & roll in portrait camera view)
    _accelSub = accelerometerEventStream().listen((AccelerometerEvent event) {
      if (!_isDragging && mounted) {
        final mag = math.sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        );
        if (mag < 0.5) return; // Ignore free-fall / violent shock

        // Portrait mode with screen toward user and camera lens on back pointing away:
        // - At horizon upright: gravity reaction is on +Y axis (y ≈ 9.8, z ≈ 0) => pitch = 0°
        // - Tilting up to zenith: gravity shifts to -Z axis (y ≈ 0, z ≈ -9.8) => pitch = +90°
        // - Tilting down to nadir: gravity shifts to +Z axis (y ≈ 0, z ≈ +9.8) => pitch = -90°
        final pitchDeg = math.atan2(-event.z, event.y) * 180.0 / math.pi;

        // Roll: rotation around optical axis (event.x is lateral tilt)
        final rollDeg = math.atan2(event.x, event.y) * 180.0 / math.pi;

        final rawPitch = pitchDeg.clamp(-85.0, 85.0);
        final rawRoll = rollDeg.clamp(-90.0, 90.0);

        _targetPitch = rawPitch;
        _targetRoll = rawRoll;

        if (!_pitchRollInitialized) {
          _pitch = rawPitch;
          _roll = rawRoll;
          _pitchRollInitialized = true;
        }
      }
    });

    // 3. 50 FPS Low-Pass Sensor Smoothing Ticker
    // Decouples high-frequency sensor noise from the UI, completely eliminating jarring and vibrating
    _smoothTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (_isDragging || !mounted) return;

      // Shortest angular difference for heading (handles 0°/360° boundary smoothly)
      double dHeading = (_targetHeading - _heading) % 360.0;
      if (dHeading > 180.0) dHeading -= 360.0;
      if (dHeading < -180.0) dHeading += 360.0;

      final dPitch = _targetPitch - _pitch;
      final dRoll = _targetRoll - _roll;

      // Deadband: ignore micro-tremors below 0.05 degrees to avoid redundant paints
      if (dHeading.abs() < 0.05 && dPitch.abs() < 0.05 && dRoll.abs() < 0.05) {
        return;
      }

      // Exponential Moving Average (alpha 0.18 provides immediate responsiveness with buttery smoothness)
      const double alpha = 0.18;
      final newHeading = (_heading + dHeading * alpha + 360.0) % 360.0;
      final newPitch = (_pitch + dPitch * alpha).clamp(-85.0, 85.0);
      final newRoll = (_roll + dRoll * alpha).clamp(-90.0, 90.0);

      setState(() {
        _heading = newHeading;
        _pitch = newPitch;
        _roll = newRoll;
      });
    });
  }

  @override
  void dispose() {
    _compassSub?.cancel();
    _accelSub?.cancel();
    _smoothTimer?.cancel();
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
          _targetHeading = _heading;
          _targetPitch = _pitch;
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
              milkyWay: widget.milkyWay,
              constellations: widget.constellations,
              showSun: widget.showSun,
              showMoon: widget.showMoon,
              showMilkyWay: widget.showMilkyWay,
              showConstellations: widget.showConstellations,
              showGrid: widget.showGrid,
            ),
          ),

          // 3. Floating Quick-Filter Chips in AR HUD
          Positioned(
            top: 16,
            right: 16,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                _buildARFilterChip(
                  label: "☀️ Sun",
                  active: widget.showSun,
                  activeColor: const Color(0xFFFFB703),
                  onTap: () {
                    widget.onToggleSun?.call(!widget.showSun);
                  },
                ),
                _buildARFilterChip(
                  label: "🌙 Moon",
                  active: widget.showMoon,
                  activeColor: const Color(0xFF38BDF8),
                  onTap: () {
                    widget.onToggleMoon?.call(!widget.showMoon);
                  },
                ),
                _buildARFilterChip(
                  label: "🌌 Milky Way",
                  active: widget.showMilkyWay,
                  activeColor: const Color(0xFFA855F7),
                  onTap: () {
                    widget.onToggleMilkyWay?.call(!widget.showMilkyWay);
                  },
                ),
                _buildARFilterChip(
                  label: "✨ Stars",
                  active: widget.showConstellations,
                  activeColor: const Color(0xFF38BDF8),
                  onTap: () {
                    widget.onToggleConstellations?.call(!widget.showConstellations);
                  },
                ),
                if (widget.onOpenConstellationPicker != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: widget.onOpenConstellationPicker,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.5)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune, size: 12, color: Color(0xFF38BDF8)),
                            SizedBox(width: 4),
                            Text("Pick", style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  ),
                _buildARFilterChip(
                  label: "🧭 3D Compass",
                  active: _show3DCompass,
                  activeColor: const Color(0xFF10B981),
                  onTap: () {
                    setState(() {
                      _show3DCompass = !_show3DCompass;
                    });
                  },
                ),
              ],
            ),
          ),

          // 4. Floating 3D Spherical Compass in AR mode
          if (_show3DCompass)
            Positioned(
              bottom: 24,
              left: 16,
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _expand3DCompass = !_expand3DCompass;
                  });
                },
                child: Container(
                  width: _expand3DCompass ? 200 : 100,
                  height: _expand3DCompass ? 200 : 100,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Compass3DSphere(
                            sunPosition: widget.sunPosition,
                            moonPosition: widget.moonPosition,
                            sunTrajectory: widget.sunTrajectory,
                            moonTrajectory: widget.moonTrajectory,
                            milkyWay: widget.milkyWay,
                            constellations: widget.constellations,
                            showSun: widget.showSun,
                            showMoon: widget.showMoon,
                            showMilkyWay: widget.showMilkyWay,
                            showConstellations: widget.showConstellations,
                            heading: _heading,
                            pitch: (_pitch + 90.0).clamp(0.0, 90.0),
                            roll: _roll,
                            isMini: !_expand3DCompass,
                          ),
                        ),
                        Positioned(
                          bottom: 4,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                "${_heading.toStringAsFixed(0)}°",
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
  final MilkyWayData? milkyWay;
  final List<ConstellationData>? constellations;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final bool showGrid;

  static const double fovH = 65.0; // Horizontal field of view in degrees

  // Precomputed camera basis vectors in ENU (East-North-Up) world frame
  late final double _fx, _fy, _fz; // Forward optical axis
  late final double _rx, _ry, _rz; // Camera Right vector
  late final double _ux, _uy, _uz; // Camera Up vector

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
    this.currentMinuteOfDay = 720,
    this.milkyWay,
    this.constellations,
    required this.showSun,
    required this.showMoon,
    this.showMilkyWay = true,
    this.showConstellations = true,
    required this.showGrid,
  }) {
    final hR = heading * math.pi / 180.0;
    final pR = pitch * math.pi / 180.0;
    final rR = roll * math.pi / 180.0;

    // Optical forward axis in ENU
    _fx = math.cos(pR) * math.sin(hR);
    _fy = math.cos(pR) * math.cos(hR);
    _fz = math.sin(pR);

    // Unrolled up and right vectors
    final u0x = -math.sin(pR) * math.sin(hR);
    final u0y = -math.sin(pR) * math.cos(hR);
    final u0z = math.cos(pR);

    final r0x = math.cos(hR);
    final r0y = -math.sin(hR);
    final r0z = 0.0;

    // Apply roll around camera forward axis
    final cosR = math.cos(rR);
    final sinR = math.sin(rR);

    _rx = cosR * r0x + sinR * u0x;
    _ry = cosR * r0y + sinR * u0y;
    _rz = cosR * r0z + sinR * u0z;

    _ux = -sinR * r0x + cosR * u0x;
    _uy = -sinR * r0y + cosR * u0y;
    _uz = -sinR * r0z + cosR * u0z;
  }

  /// True 3D Pinhole Camera Perspective Projection.
  /// Converts spherical horizontal coordinates (Azimuth, Altitude) to 2D screen coordinates.
  /// Correctly handles any pitch, heading, and roll without distortion or gimbal lock.
  Offset? _project(double az, double alt, Size size) {
    final azR = az * math.pi / 180.0;
    final altR = alt * math.pi / 180.0;
    final xw = math.cos(altR) * math.sin(azR);
    final yw = math.cos(altR) * math.cos(azR);
    final zw = math.sin(altR);

    // Camera space coordinates via dot product with camera basis vectors
    final xc = xw * _rx + yw * _ry + zw * _rz;
    final yc = xw * _ux + yw * _uy + zw * _uz;
    final zc = xw * _fx + yw * _fy + zw * _fz;

    // Strictly reject points behind or flush with the camera lens plane
    if (zc <= 0.05) return null;

    final fovHRad = fovH * math.pi / 180.0;
    final f = (size.width / 2.0) / math.tan(fovHRad / 2.0);

    final px = (size.width / 2.0) + (xc / zc) * f;
    final py = (size.height / 2.0) - (yc / zc) * f;

    // Bounded coordinates check to prevent extreme off-screen overflows
    if (px < -size.width * 2 || px > size.width * 3 ||
        py < -size.height * 2 || py > size.height * 3) {
      return null;
    }

    return Offset(px, py);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (showGrid) {
      _drawHorizonAndPitch(canvas, size);
      _drawCompassTape(canvas, size);
    }

    if (showSun && sunTrajectory.isNotEmpty) {
      _drawTrajectory(canvas, size, sunTrajectory, const Color(0xFFFFB703), true);
    }

    if (showMoon && moonTrajectory.isNotEmpty) {
      _drawTrajectory(canvas, size, moonTrajectory, const Color(0xFF38BDF8), false);
    }

    if (showSun) {
      _drawCurrentMarker(canvas, size, sunPosition, const Color(0xFFFFB703), "Sun", true);
      _drawOffscreenPointer(canvas, size, sunPosition, const Color(0xFFFFB703), "Sun", true);
    }

    if (showMoon) {
      _drawCurrentMarker(canvas, size, moonPosition, const Color(0xFF38BDF8), "Moon", false);
      _drawOffscreenPointer(canvas, size, moonPosition, const Color(0xFF38BDF8), "Moon", false);
    }

    if (showMilkyWay && milkyWay != null) {
      _drawMilkyWayArch(canvas, size, milkyWay!.planePoints);
      _drawGalacticCore(canvas, size, milkyWay!.corePosition);
    }

    if (showConstellations && constellations != null && constellations!.isNotEmpty) {
      _drawConstellations(canvas, size, constellations!);
    }

    _drawReticle(canvas, size);
  }

  void _drawConstellations(Canvas canvas, Size size, List<ConstellationData> constellations) {
    final linePaint = Paint()
      ..color = const Color(0x997DD3FC)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final lineGlowPaint = Paint()
      ..color = const Color(0x4438BDF8)
      ..strokeWidth = 4.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);

    final starPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final starGlowPaint = Paint()
      ..color = const Color(0x6638BDF8)
      ..style = PaintingStyle.fill;

    for (final c in constellations) {
      // 1. Project all stars of this constellation
      final projectedStars = <Offset?>[];
      for (final s in c.stars) {
        projectedStars.add(_project(s.azimuth, s.altitude, size));
      }

      // 2. Draw lines between stars
      for (final line in c.lines) {
        if (line.length >= 2) {
          final iA = line[0];
          final iB = line[1];
          if (iA < projectedStars.length && iB < projectedStars.length) {
            final pA = projectedStars[iA];
            final pB = projectedStars[iB];
            if (pA != null && pB != null) {
              if ((pA - pB).distance < size.width * 0.9) {
                canvas.drawLine(pA, pB, lineGlowPaint);
                canvas.drawLine(pA, pB, linePaint);
              }
            }
          }
        }
      }

      // 3. Draw star nodes & major star names
      for (int i = 0; i < c.stars.length; i++) {
        final p = projectedStars[i];
        if (p == null) continue;

        if (p.dx < -20 || p.dx > size.width + 20 || p.dy < -20 || p.dy > size.height + 20) {
          continue;
        }

        final star = c.stars[i];
        final nodeRadius = (4.5 - star.magnitude * 0.6).clamp(2.0, 5.0);

        if (star.magnitude < 2.0) {
          canvas.drawCircle(p, nodeRadius + 3.0, starGlowPaint);
        }
        canvas.drawCircle(p, nodeRadius, starPaint);

        if (star.magnitude < 1.5) {
          final tp = TextPainter(
            text: TextSpan(
              text: star.name,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 9,
                fontWeight: FontWeight.w500,
                shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(p.dx + nodeRadius + 3, p.dy - 6));
        }
      }

      // 4. Draw constellation name banner at centroid
      final centerP = _project(c.centerAzimuth, c.centerAltitude, size);
      if (centerP != null &&
          centerP.dx >= 0 &&
          centerP.dx <= size.width &&
          centerP.dy >= 0 &&
          centerP.dy <= size.height) {
        final tp = TextPainter(
          text: TextSpan(
            text: "✨ ${c.name}",
            style: const TextStyle(
              color: Color(0xFFBAE6FD),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              shadows: [Shadow(color: Colors.black, blurRadius: 4)],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();

        final pillRect = Rect.fromCenter(
          center: Offset(centerP.dx, centerP.dy - 12),
          width: tp.width + 12,
          height: tp.height + 6,
        );

        canvas.drawRRect(
          RRect.fromRectAndRadius(pillRect, const Radius.circular(6)),
          Paint()..color = const Color(0xCC0F172A),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(pillRect, const Radius.circular(6)),
          Paint()
            ..color = const Color(0x6638BDF8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8,
        );
        tp.paint(canvas, Offset(pillRect.left + 6, pillRect.top + 3));
      }
    }
  }

  void _drawMilkyWayArch(Canvas canvas, Size size, List<TrajectoryPointData> points) {
    if (points.isEmpty) return;

    final glowPaint = Paint()
      ..color = const Color(0xFFA855F7).withValues(alpha: 0.35)
      ..strokeWidth = 14.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    final spinePaint = Paint()
      ..color = const Color(0xFFC084FC).withValues(alpha: 0.65)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    final starPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.fill;

    Offset? prev;
    int idx = 0;
    for (final pt in points) {
      final p = _project(pt.azimuth, pt.altitude, size);
      if (p != null) {
        if (prev != null && (p - prev).distance < size.width * 0.5) {
          canvas.drawLine(prev, p, glowPaint);
          canvas.drawLine(prev, p, spinePaint);
          if (idx % 3 == 0) {
            canvas.drawCircle(p, 1.5, starPaint);
          }
        }
        prev = p;
      } else {
        prev = null;
      }
      idx++;
    }
  }

  void _drawGalacticCore(Canvas canvas, Size size, CelestialPosition core) {
    final p = _project(core.azimuth, core.altitude, size);
    if (p == null) return;

    // Glowing core nebula
    final coreAura = Paint()
      ..color = const Color(0xFFA855F7).withValues(alpha: 0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawCircle(p, 24, coreAura);

    // Inner bright galactic center
    canvas.drawCircle(p, 9, Paint()..color = const Color(0xFFE9D5FF));
    canvas.drawCircle(p, 9, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2);

    // Reticle crosshair
    final reticlePaint = Paint()
      ..color = const Color(0xFFC084FC).withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(p.dx - 16, p.dy), Offset(p.dx - 11, p.dy), reticlePaint);
    canvas.drawLine(Offset(p.dx + 11, p.dy), Offset(p.dx + 16, p.dy), reticlePaint);
    canvas.drawLine(Offset(p.dx, p.dy - 16), Offset(p.dx, p.dy - 11), reticlePaint);
    canvas.drawLine(Offset(p.dx, p.dy + 11), Offset(p.dx, p.dy + 16), reticlePaint);

    // Text Label
    final tp = TextPainter(
      text: TextSpan(
        text: "🌌 Milky Way Core\nAlt: ${core.altitude >= 0 ? "+" : ""}${core.altitude.toStringAsFixed(1)}° • Az: ${core.azimuth.toStringAsFixed(0)}°",
        style: const TextStyle(
          color: Color(0xFFF3E8FF),
          fontSize: 11,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Colors.black, blurRadius: 6)],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + 16));
  }

  void _drawHorizonAndPitch(Canvas canvas, Size size) {
    final horizonPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.5)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    Offset? prev;
    for (int a = 0; a <= 360; a += 5) {
      final p = _project(a.toDouble(), 0.0, size);
      if (p != null) {
        if (prev != null && (p - prev).distance < size.width * 0.75) {
          canvas.drawLine(prev, p, horizonPaint);
        }
        prev = p;
      } else {
        prev = null;
      }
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
      final p = _project(cd['a'] as double, 0.0, size);
      if (p != null &&
          p.dx >= 15 && p.dx <= size.width - 15 &&
          p.dy >= 15 && p.dy <= size.height - 15) {
        // Horizon tick
        canvas.drawLine(
          Offset(p.dx, p.dy - 6),
          Offset(p.dx, p.dy + 6),
          Paint()..color = cd['c'] as Color..strokeWidth = 2.0,
        );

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
        tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy - 22));
      }
    }
  }

  void _drawTrajectory(
    Canvas canvas,
    Size size,
    List<TrajectoryPointData> pts,
    Color color,
    bool isSun,
  ) {
    if (pts.length < 2) return;

    final abovePaint = Paint()
      ..color = color
      ..strokeWidth = isSun ? 3.0 : 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final belowPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..strokeWidth = isSun ? 8.0 : 6.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    // Draw segment by segment to avoid connecting across disconnected wraps or horizon boundaries
    for (int i = 0; i < pts.length - 1; ++i) {
      final pt1 = pts[i];
      final pt2 = pts[i + 1];

      // Defend against connecting disconnected daily segments
      final dAz = (pt1.azimuth - pt2.azimuth).abs();
      final dAlt = (pt1.altitude - pt2.altitude).abs();
      final effDAz = dAz > 180 ? 360 - dAz : dAz;
      if (effDAz > 25.0 || dAlt > 25.0) continue;

      final p1 = _project(pt1.azimuth, pt1.altitude, size);
      final p2 = _project(pt2.azimuth, pt2.altitude, size);

      if (p1 != null && p2 != null) {
        final bothAbove = pt1.isAboveHorizon && pt2.isAboveHorizon;
        if (bothAbove) {
          canvas.drawLine(p1, p2, glowPaint);
          canvas.drawLine(p1, p2, abovePaint);
        } else {
          canvas.drawLine(p1, p2, belowPaint);
        }
      }
    }

    // Hourly labels and dots on visible arc
    for (final pt in pts) {
      if (pt.minute == 0 && pt.isAboveHorizon) {
        final p = _project(pt.azimuth, pt.altitude, size);
        if (p != null &&
            p.dx >= -20 && p.dx <= size.width + 20 &&
            p.dy >= -20 && p.dy <= size.height + 20) {
          canvas.drawCircle(p, 3.5, Paint()..color = color);

          // Hourly badge on even hours
          if (pt.hour % 2 == 0) {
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
  }

  /// Prominent current-time indicator on the trajectory line
  void _drawCurrentMarker(
    Canvas canvas,
    Size size,
    CelestialPosition pos,
    Color color,
    String name,
    bool isSun,
  ) {
    final p = _project(pos.azimuth, pos.altitude, size);
    if (p == null) return;

    if (p.dx < -60 || p.dx > size.width + 60 || p.dy < -60 || p.dy > size.height + 60) {
      return;
    }

    final isAbove = pos.isAboveHorizon;

    if (isSun) {
      if (isAbove) {
        final glowPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: 0.8),
              const Color(0xFFFB8500).withValues(alpha: 0.25),
              const Color(0x00000000),
            ],
          ).createShader(Rect.fromCircle(center: p, radius: 45));
        canvas.drawCircle(p, 45, glowPaint);

        canvas.drawCircle(p, 16, Paint()..color = color);
        canvas.drawCircle(p, 16, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2);
      } else {
        canvas.drawCircle(
          p,
          12,
          Paint()
            ..color = color.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    } else {
      if (isAbove) {
        final glowPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: 0.6),
              const Color(0x00000000),
            ],
          ).createShader(Rect.fromCircle(center: p, radius: 36));
        canvas.drawCircle(p, 36, glowPaint);

        canvas.drawCircle(p, 14, Paint()..color = const Color(0xFFE2E8F0));
        canvas.drawCircle(p, 14, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.5);
      } else {
        canvas.drawCircle(
          p,
          10,
          Paint()
            ..color = color.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    // Outer "NOW" targeting ring
    canvas.drawCircle(
      p,
      22,
      Paint()
        ..color = Colors.white.withValues(alpha: isAbove ? 0.85 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Label Badge
    final h = currentMinuteOfDay ~/ 60;
    final m = currentMinuteOfDay % 60;
    final timeStr = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    final altStr = '${pos.altitude.round()}°';
    final horizonStatus = isAbove ? "" : " (Below Horizon)";
    final icon = isSun ? "☀️" : "🌙";
    final label = isSun
        ? "$icon Sun $timeStr • Alt $altStr$horizonStatus"
        : "$icon ${moonPhase.name} ${moonPhase.illuminationPercent}% • Alt $altStr$horizonStatus";

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final badgeRect = Rect.fromCenter(
      center: Offset(p.dx, p.dy + (isAbove ? 34 : 24)),
      width: tp.width + 14,
      height: 20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(6)),
      Paint()..color = const Color(0xEE0B1120),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(badgeRect, const Radius.circular(6)),
      Paint()
        ..color = color.withValues(alpha: isAbove ? 0.7 : 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + (isAbove ? 34 : 24) - tp.height / 2));
  }

  /// Directional pointer on screen border when celestial object is off-screen
  void _drawOffscreenPointer(
    Canvas canvas,
    Size size,
    CelestialPosition pos,
    Color color,
    String name,
    bool isSun,
  ) {
    final azR = pos.azimuth * math.pi / 180.0;
    final altR = pos.altitude * math.pi / 180.0;
    final xw = math.cos(altR) * math.sin(azR);
    final yw = math.cos(altR) * math.cos(azR);
    final zw = math.sin(altR);

    final xc = xw * _rx + yw * _ry + zw * _rz;
    final yc = xw * _ux + yw * _uy + zw * _uz;
    final zc = xw * _fx + yw * _fy + zw * _fz;

    final fovHRad = fovH * math.pi / 180.0;
    final f = (size.width / 2.0) / math.tan(fovHRad / 2.0);

    // If fully visible in camera viewport, don't show offscreen pointer
    if (zc > 0.05) {
      final px = (size.width / 2.0) + (xc / zc) * f;
      final py = (size.height / 2.0) - (yc / zc) * f;
      if (px >= 30 && px <= size.width - 30 && py >= 30 && py <= size.height - 30) {
        return;
      }
    }

    // Direction on screen
    final dx = zc > 0 ? xc : -xc;
    final dy = zc > 0 ? -yc : yc;
    final angle = math.atan2(dy, dx);

    final cx = size.width / 2.0;
    final cy = size.height / 2.0;
    final maxRx = cx - 45.0;
    final maxRy = cy - 65.0;

    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    double scale = 1.0;
    if (cosA.abs() * maxRy > sinA.abs() * maxRx) {
      scale = (maxRx / cosA.abs());
    } else {
      scale = (maxRy / sinA.abs());
    }

    final posX = cx + cosA * scale;
    final posY = cy + sinA * scale;

    final icon = isSun ? "☀️" : "🌙";
    final tp = TextPainter(
      text: TextSpan(
        text: "$icon $name",
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final chipRect = Rect.fromCenter(
      center: Offset(posX, posY),
      width: tp.width + 20,
      height: 24,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(chipRect, const Radius.circular(12)),
      Paint()..color = const Color(0xEE0F172A),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(chipRect, const Radius.circular(12)),
      Paint()
        ..color = color.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    tp.paint(canvas, Offset(posX - tp.width / 2, posY - tp.height / 2));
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
