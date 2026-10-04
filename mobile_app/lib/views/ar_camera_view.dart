import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import '../models/ephemeris_models.dart';
import '../models/meteor_shower.dart';
import '../services/sensor_service.dart';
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
  final List<MeteorShowerPosition>? meteorShowers;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final bool showMeteors;
  final bool showGrid;
  final MilkyWayDisplayMode milkyWayMode;
  final double milkyWayOpacity;
  final ValueChanged<bool>? onToggleSun;
  final ValueChanged<bool>? onToggleMoon;
  final ValueChanged<bool>? onToggleMilkyWay;
  final ValueChanged<MilkyWayDisplayMode>? onMilkyWayModeChanged;
  final ValueChanged<double>? onMilkyWayOpacityChanged;
  final ValueChanged<bool>? onToggleConstellations;
  final ValueChanged<bool>? onToggleMeteors;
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
    this.meteorShowers,
    this.showSun = true,
    this.showMoon = true,
    this.showMilkyWay = true,
    this.showConstellations = true,
    this.showMeteors = true,
    this.showGrid = true,
    this.milkyWayMode = MilkyWayDisplayMode.virtual,
    this.milkyWayOpacity = 0.65,
    this.onToggleSun,
    this.onToggleMoon,
    this.onToggleMilkyWay,
    this.onMilkyWayModeChanged,
    this.onMilkyWayOpacityChanged,
    this.onToggleConstellations,
    this.onToggleMeteors,
    this.onOpenConstellationPicker,
  });

  @override
  State<ARCameraView> createState() => _ARCameraViewState();
}

class _ARCameraViewState extends State<ARCameraView> {
  CameraController? _cameraController;
  bool _isCameraReady = false;
  ui.Image? _milkyWayImage;

  // Filtered values (smoothed via low-pass EMA filter)
  double _heading = 180.0; // 0 = N, 90 = E, 180 = S, 270 = W
  double _pitch = 10.0;    // 0 = horizon, 90 = zenith, -90 = nadir
  double _roll = 0.0;
  bool _isDragging = false;
  bool _show3DCompass = true;
  bool _expand3DCompass = false;
  bool _isUpsideDown = false;
  InversionMode _inversionMode = InversionMode.auto;

  VoidCallback? _sensorListener;
  VoidCallback? _upsideDownListener;
  VoidCallback? _inversionModeListener;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _initSensors();
    _loadMilkyWayImage();
  }

  Future<void> _loadMilkyWayImage() async {
    try {
      final data = await rootBundle.load('assets/images/milkyway.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _milkyWayImage = frame.image;
        });
      }
    } catch (e) {
      debugPrint("Milky Way asset loading fallback: $e");
    }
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
    final sensorService = SensorService();
    sensorService.start();
    _isUpsideDown = sensorService.isUpsideDown.value;
    _inversionMode = sensorService.inversionMode.value;

    _upsideDownListener = () {
      if (mounted) {
        setState(() {
          _isUpsideDown = sensorService.isUpsideDown.value;
        });
      }
    };
    sensorService.isUpsideDown.addListener(_upsideDownListener!);

    _inversionModeListener = () {
      if (mounted) {
        setState(() {
          _inversionMode = sensorService.inversionMode.value;
        });
      }
    };
    sensorService.inversionMode.addListener(_inversionModeListener!);

    _sensorListener = () {
      if (!_isDragging && mounted) {
        // Sticky deadband: the sky is static, so ignore sensor noise below the
        // threshold; beyond it, follow the device continuously (no snapping).
        final h = _stickyAngle(_heading, sensorService.heading.value, _poseDeadbandDeg, wrap: true);
        final p = _stickyAngle(_pitch, sensorService.pitch.value, _poseDeadbandDeg);
        final r = _stickyAngle(_roll, sensorService.roll.value, _poseDeadbandDeg * 1.5);
        if (h != _heading || p != _pitch || r != _roll) {
          setState(() {
            _heading = h;
            _pitch = p;
            _roll = r;
          });
        }
      }
    };
    sensorService.heading.addListener(_sensorListener!);
    sensorService.pitch.addListener(_sensorListener!);
    sensorService.roll.addListener(_sensorListener!);
  }

  static const double _poseDeadbandDeg = 0.35;

  /// Returns [current] unless [target] is further than [dead] degrees away,
  /// in which case it trails the target by exactly [dead] degrees.
  static double _stickyAngle(double current, double target, double dead, {bool wrap = false}) {
    var d = target - current;
    if (wrap) {
      d = ((d + 540.0) % 360.0) - 180.0;
    }
    if (d.abs() <= dead) return current;
    final next = current + d - (d > 0 ? dead : -dead);
    return wrap ? (next % 360.0 + 360.0) % 360.0 : next;
  }

  @override
  void dispose() {
    final sensorService = SensorService();
    if (_upsideDownListener != null) {
      sensorService.isUpsideDown.removeListener(_upsideDownListener!);
    }
    if (_inversionModeListener != null) {
      sensorService.inversionMode.removeListener(_inversionModeListener!);
    }
    if (_sensorListener != null) {
      sensorService.heading.removeListener(_sensorListener!);
      sensorService.pitch.removeListener(_sensorListener!);
      sensorService.roll.removeListener(_sensorListener!);
      sensorService.stop();
    }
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
          RepaintBoundary(
            child: CustomPaint(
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
              meteorShowers: widget.meteorShowers,
              showSun: widget.showSun,
              showMoon: widget.showMoon,
              showMilkyWay: widget.showMilkyWay,
              showConstellations: widget.showConstellations,
              showMeteors: widget.showMeteors,
              showGrid: widget.showGrid,
              milkyWayImage: _milkyWayImage,
              milkyWayMode: widget.milkyWayMode,
              milkyWayOpacity: widget.milkyWayOpacity,
            ),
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
                if (widget.showMilkyWay) ...[
                  _buildARFilterChip(
                    label: widget.milkyWayMode == MilkyWayDisplayMode.virtual
                        ? "🌌 Virtual"
                        : "🟣 Purple Line",
                    active: true,
                    activeColor: widget.milkyWayMode == MilkyWayDisplayMode.virtual
                        ? const Color(0xFFA855F7)
                        : const Color(0xFFE879F9),
                    onTap: () {
                      final next = widget.milkyWayMode == MilkyWayDisplayMode.virtual
                          ? MilkyWayDisplayMode.line
                          : MilkyWayDisplayMode.virtual;
                      widget.onMilkyWayModeChanged?.call(next);
                    },
                  ),
                  if (widget.milkyWayMode == MilkyWayDisplayMode.virtual)
                    _buildARFilterChip(
                      label: "✨ ${(widget.milkyWayOpacity * 100).round()}%",
                      active: true,
                      activeColor: const Color(0xFF38BDF8),
                      onTap: () {
                        double next = widget.milkyWayOpacity + 0.25;
                        if (next > 1.05) next = 0.35;
                        widget.onMilkyWayOpacityChanged?.call(next);
                      },
                    ),
                ],
                _buildARFilterChip(
                  label: "✨ Stars",
                  active: widget.showConstellations,
                  activeColor: const Color(0xFF38BDF8),
                  onTap: () {
                    widget.onToggleConstellations?.call(!widget.showConstellations);
                  },
                ),
                _buildARFilterChip(
                  label: "☄️ Meteors",
                  active: widget.showMeteors,
                  activeColor: const Color(0xFFF59E0B),
                  onTap: () {
                    widget.onToggleMeteors?.call(!widget.showMeteors);
                  },
                ),
                _buildARFilterChip(
                  label: _inversionMode == InversionMode.auto
                      ? (_isUpsideDown ? "🔄 Auto (Inv)" : "📱 Auto")
                      : (_inversionMode == InversionMode.inverted
                          ? "🔄 Inverted"
                          : "📱 Normal"),
                  active: _isUpsideDown,
                  activeColor: const Color(0xFF10B981),
                  onTap: () {
                    final sensorService = SensorService();
                    sensorService.cycleInversionMode();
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
  final List<MeteorShowerPosition>? meteorShowers;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final bool showMeteors;
  final bool showGrid;
  final ui.Image? milkyWayImage;
  final MilkyWayDisplayMode milkyWayMode;
  final double milkyWayOpacity;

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
    this.meteorShowers,
    required this.showSun,
    required this.showMoon,
    this.showMilkyWay = true,
    this.showConstellations = true,
    this.showMeteors = true,
    required this.showGrid,
    this.milkyWayImage,
    this.milkyWayMode = MilkyWayDisplayMode.virtual,
    this.milkyWayOpacity = 0.65,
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
      if (milkyWayMode == MilkyWayDisplayMode.virtual) {
        _drawMilkyWayVirtual(canvas, size, milkyWay!.planePoints, milkyWay!.corePosition);
      } else {
        _drawMilkyWayArch(canvas, size, milkyWay!.planePoints);
      }
      _drawGalacticCore(canvas, size, milkyWay!.corePosition);
    }

    if (showConstellations && constellations != null && constellations!.isNotEmpty) {
      _drawConstellations(canvas, size, constellations!);
    }

    if (showMeteors && meteorShowers != null) {
      _drawMeteorShowers(canvas, size, meteorShowers!);
    }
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

  void _drawMilkyWayVirtual(
    Canvas canvas,
    Size size,
    List<TrajectoryPointData> points,
    CelestialPosition core,
  ) {
    if (points.isEmpty) return;

    final opacity = milkyWayOpacity.clamp(0.05, 1.0);

    // 1. If real photographic texture is available, project the image along the galactic arch
    if (milkyWayImage != null) {
      final img = milkyWayImage!;
      final imgW = img.width.toDouble();
      final imgH = img.height.toDouble();

      for (int i = 0; i < points.length - 1; i++) {
        final pt1 = points[i];
        final pt2 = points[i + 1];

        final p1 = _project(pt1.azimuth, pt1.altitude, size);
        final p2 = _project(pt2.azimuth, pt2.altitude, size);

        if (p1 == null || p2 == null) continue;
        final dir = p2 - p1;
        final dist = dir.distance;
        if (dist > size.width * 0.55 || dist < 0.5) continue; // Screen edge wrap guard

        final angle = math.atan2(dir.dy, dir.dx);
        final mid = Offset((p1.dx + p2.dx) / 2.0, (p1.dy + p2.dy) / 2.0);

        // Distance from current slice to galactic core (Sagittarius A* at l = 0 / 360)
        final lDeg = (i * 5.0) % 360.0;
        final distToCore = math.min(lDeg, 360.0 - lDeg);

        // Galactic bulge is broader near core (~28° of sky) and narrower at anticenter (~16°)
        final coreWeight = (1.0 - (distToCore / 90.0).clamp(0.0, 1.0));
        final bandDeg = 16.0 + 12.0 * coreWeight;
        final halfWidthPx = (bandDeg / fovH) * size.width * 0.5;

        // Texture slice mapped along galactic longitude (with bulge centered at ~38% of image)
        final u1 = ((lDeg / 360.0 + 0.38) % 1.0) * imgW;
        final u2 = (((lDeg + 5.0) / 360.0 + 0.38) % 1.0) * imgW;
        double sliceW = (u2 - u1).abs();
        if (sliceW < 1.0 || sliceW > imgW * 0.2) {
          sliceW = (5.0 / 360.0) * imgW;
        }

        final srcRect = Rect.fromLTWH(
          u1.clamp(0.0, imgW - sliceW),
          0.0,
          sliceW.clamp(1.0, imgW),
          imgH,
        );

        final dstRect = Rect.fromCenter(
          center: Offset.zero,
          width: dist * 1.25,
          height: halfWidthPx * 2.2,
        );

        canvas.save();
        canvas.translate(mid.dx, mid.dy);
        canvas.rotate(angle);

        // Paint textured celestial slice with realistic additive screen blend
        final imgPaint = Paint()
          ..color = Colors.white.withValues(alpha: opacity)
          ..blendMode = BlendMode.screen
          ..filterQuality = FilterQuality.medium;

        canvas.drawImageRect(img, srcRect, dstRect, imgPaint);
        canvas.restore();
      }
    }

    // 2. Continuous celestial ambient glow & interstellar dust lanes (ensures smooth seamless blending)
    final nebulaGlowPaint = Paint()
      ..color = const Color(0xFF8B5CF6).withValues(alpha: opacity * 0.28)
      ..strokeWidth = 36.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);

    final dustLanePaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: opacity * 0.18)
      ..strokeWidth = 14.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    final coreGlowPaint = Paint()
      ..color = const Color(0xFFFFD166).withValues(alpha: opacity * 0.32)
      ..strokeWidth = 8.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

    Offset? prevP;
    for (int i = 0; i < points.length; i++) {
      final p = _project(points[i].azimuth, points[i].altitude, size);
      if (p != null) {
        if (prevP != null && (p - prevP).distance < size.width * 0.5) {
          canvas.drawLine(prevP, p, nebulaGlowPaint);
          canvas.drawLine(prevP, p, dustLanePaint);

          final lDeg = (i * 5.0) % 360.0;
          final distToCore = math.min(lDeg, 360.0 - lDeg);
          if (distToCore <= 40.0) {
            canvas.drawLine(prevP, p, coreGlowPaint);
          }
        }
        prevP = p;
      } else {
        prevP = null;
      }
    }

    // 3. Prominent Galactic Bulge halo at Sagittarius A* (Galactic Center)
    final coreP = _project(core.azimuth, core.altitude, size);
    if (coreP != null) {
      final bulgePaint = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFE082).withValues(alpha: opacity * 0.55),
            const Color(0xFFA855F7).withValues(alpha: opacity * 0.35),
            const Color(0xFF38BDF8).withValues(alpha: opacity * 0.15),
            const Color(0x00000000),
          ],
          stops: const [0.0, 0.35, 0.65, 1.0],
        ).createShader(Rect.fromCircle(center: coreP, radius: 55));
      canvas.drawCircle(coreP, 55, bulgePaint);
    }
  }

  void _drawMilkyWayArch(Canvas canvas, Size size, List<TrajectoryPointData> points) {
    if (points.isEmpty) return;

    // 1. Wide diffuse nebulous band (width ~25° of sky)
    final wideBandPaint = Paint()
      ..color = const Color(0xFF7C3AED).withValues(alpha: 0.18)
      ..strokeWidth = 48.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);

    // 2. Mid purple glowing ribbon
    final glowPaint = Paint()
      ..color = const Color(0xFFA855F7).withValues(alpha: 0.35)
      ..strokeWidth = 18.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    // 3. Crisp central galactic spine
    final spinePaint = Paint()
      ..color = const Color(0xFFE9D5FF).withValues(alpha: 0.75)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;

    final starPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    Offset? prev;
    int idx = 0;
    for (final pt in points) {
      final p = _project(pt.azimuth, pt.altitude, size);
      if (p != null) {
        if (prev != null && (p - prev).distance < size.width * 0.5) {
          canvas.drawLine(prev, p, wideBandPaint);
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

  void _drawMeteorShowers(Canvas canvas, Size size, List<MeteorShowerPosition> showers) {
    for (final shower in showers) {
      if (!shower.isCurrentlyActive) continue;
      final p = _project(shower.radiantAzimuth, shower.radiantAltitude, size);
      if (p == null) continue;

      // Glow halo
      final glowPaint = Paint()
        ..color = const Color(0xFFF59E0B).withValues(alpha: shower.isPeakToday ? 0.45 : 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
      canvas.drawCircle(p, 16, glowPaint);

      // Starburst radiant icon (8-pointed star)
      final starburstPaint = Paint()
        ..color = const Color(0xFFFCD34D)
        ..style = PaintingStyle.fill;
      final starStroke = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;

      final path = Path();
      const numPoints = 8;
      const outerR = 9.0;
      const innerR = 4.0;
      for (int i = 0; i < numPoints * 2; i++) {
        final r = i.isEven ? outerR : innerR;
        final theta = i * math.pi / numPoints - math.pi / 2;
        final x = p.dx + r * math.cos(theta);
        final y = p.dy + r * math.sin(theta);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();
      canvas.drawPath(path, starburstPaint);
      canvas.drawPath(path, starStroke);

      // Simulated meteor trails radiating outward
      final trailPaint = Paint()
        ..color = const Color(0xFFF59E0B).withValues(alpha: 0.6)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      for (int t = 0; t < 3; t++) {
        final angle = (t * 120.0 + 35.0) * math.pi / 180.0;
        final tStart = Offset(p.dx + math.cos(angle) * 14.0, p.dy + math.sin(angle) * 14.0);
        final tEnd = Offset(p.dx + math.cos(angle) * 30.0, p.dy + math.sin(angle) * 30.0);
        canvas.drawLine(tStart, tEnd, trailPaint);
      }

      // Radiant label
      final rateStr = shower.estimatedVisibleRate > 0
          ? "~${shower.estimatedVisibleRate.round()}/hr"
          : "Radiant low";
      final peakTag = shower.isPeakToday ? " ★ PEAK" : "";
      final tp = TextPainter(
        text: TextSpan(
          text: "☄️ ${shower.info.name}$peakTag\n$rateStr • Alt: ${shower.radiantAltitude.round()}°",
          style: const TextStyle(
            color: Color(0xFFFEF3C7),
            fontSize: 10,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(color: Colors.black, blurRadius: 6)],
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.dx - tp.width / 2, p.dy + 14));
    }
  }

  @override
  bool shouldRepaint(covariant AROverlayPainter oldDelegate) {
    return oldDelegate.heading != heading ||
        oldDelegate.pitch != pitch ||
        oldDelegate.roll != roll ||
        oldDelegate.showSun != showSun ||
        oldDelegate.showMoon != showMoon ||
        oldDelegate.showMilkyWay != showMilkyWay ||
        oldDelegate.milkyWayMode != milkyWayMode ||
        oldDelegate.milkyWayOpacity != milkyWayOpacity ||
        oldDelegate.milkyWayImage != milkyWayImage ||
        oldDelegate.showConstellations != showConstellations ||
        oldDelegate.showMeteors != showMeteors ||
        oldDelegate.showGrid != showGrid ||
        oldDelegate.milkyWay != milkyWay ||
        oldDelegate.constellations != constellations ||
        oldDelegate.meteorShowers != meteorShowers ||
        oldDelegate.currentMinuteOfDay != currentMinuteOfDay ||
        oldDelegate.currentTimeStr != currentTimeStr ||
        oldDelegate.sunPosition.azimuth != sunPosition.azimuth ||
        oldDelegate.sunPosition.altitude != sunPosition.altitude ||
        oldDelegate.moonPosition.azimuth != moonPosition.azimuth ||
        oldDelegate.moonPosition.altitude != moonPosition.altitude;
  }
}
