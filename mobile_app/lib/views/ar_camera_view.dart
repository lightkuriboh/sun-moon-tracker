import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;
import '../models/ephemeris_models.dart';
import '../models/meteor_shower.dart';
import '../services/sensor_service.dart';
import '../services/sky_sphere_service.dart';
import 'compass_3d_view.dart';
import '../l10n/app_localizations.dart';

class CameraOrientation {
  final double heading;
  final double pitch;
  final double roll;
  final Matrix3 viewMatrix;

  const CameraOrientation(this.heading, this.pitch, this.roll, this.viewMatrix);
}

class ARCameraView extends StatefulWidget {
  final bool isActive;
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
  final bool show3DCompass;
  final ValueChanged<bool>? onToggleSun;
  final ValueChanged<bool>? onToggleMoon;
  final ValueChanged<bool>? onToggleMilkyWay;
  final ValueChanged<MilkyWayDisplayMode>? onMilkyWayModeChanged;
  final ValueChanged<double>? onMilkyWayOpacityChanged;
  final ValueChanged<bool>? onToggleConstellations;
  final ValueChanged<bool>? onToggleMeteors;
  final ValueChanged<bool>? onToggle3DCompass;
  final VoidCallback? onOpenConstellationPicker;

  const ARCameraView({
    super.key,
    this.isActive = true,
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
    this.show3DCompass = true,
    this.milkyWayMode = MilkyWayDisplayMode.virtual,
    this.milkyWayOpacity = 0.65,
    this.onToggleSun,
    this.onToggleMoon,
    this.onToggleMilkyWay,
    this.onMilkyWayModeChanged,
    this.onMilkyWayOpacityChanged,
    this.onToggleConstellations,
    this.onToggleMeteors,
    this.onToggle3DCompass,
    this.onOpenConstellationPicker,
  });

  @override
  State<ARCameraView> createState() => _ARCameraViewState();
}

class _ARCameraViewState extends State<ARCameraView> with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _isCameraReady = false;
  ui.Image? _milkyWayImage;
  double _cameraFov = 80.0; // Horizontal field of view in degrees (default: widest angle 80°)
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;

  // Filtered values (smoothed via low-pass EMA filter)
  double _heading = 180.0; // 0 = N, 90 = E, 180 = S, 270 = W
  double _pitch = 10.0;    // 0 = horizon, 90 = zenith, -90 = nadir
  double _roll = 0.0;
  bool _isDragging = false;
  bool get _show3DCompass => widget.show3DCompass;
  bool _expand3DCompass = false;
  bool _showTrimControls = false;

  late final ValueNotifier<CameraOrientation> _poseNotifier;
  VoidCallback? _sensorListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poseNotifier = ValueNotifier<CameraOrientation>(
      CameraOrientation(
        _heading,
        _pitch,
        _roll,
        SensorService.computeViewMatrix(_heading, _pitch, _roll),
      ),
    );
    SkySphereService().updateTrajectories(
      widget.sunTrajectory,
      widget.moonTrajectory,
    );
    _initCamera();
    _initSensors();
    _loadMilkyWayImage();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _pauseSensorsAndCamera();
    } else if (state == AppLifecycleState.resumed && widget.isActive) {
      _resumeSensorsAndCamera();
    }
  }

  @override
  void didUpdateWidget(covariant ARCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sunTrajectory != oldWidget.sunTrajectory ||
        widget.moonTrajectory != oldWidget.moonTrajectory) {
      SkySphereService().updateTrajectories(
        widget.sunTrajectory,
        widget.moonTrajectory,
      );
    }
    if (oldWidget.isActive != widget.isActive) {
      if (!widget.isActive) {
        _pauseSensorsAndCamera();
      } else {
        _resumeSensorsAndCamera();
      }
    }
  }

  void _pauseSensorsAndCamera() {
    final sensorService = SensorService();
    if (_sensorListener != null) {
      sensorService.heading.removeListener(_sensorListener!);
      sensorService.pitch.removeListener(_sensorListener!);
      sensorService.roll.removeListener(_sensorListener!);
      sensorService.stop();
      _sensorListener = null;
    }
    _cameraController?.pausePreview();
  }

  void _resumeSensorsAndCamera() {
    _initSensors();
    _cameraController?.resumePreview();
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

      // Select back camera: prioritize ultra-wide or wide angle camera
      final backCameras = cameras.where((c) => c.lensDirection == CameraLensDirection.back).toList();
      CameraDescription selectedCamera = cameras.first;
      if (backCameras.isNotEmpty) {
        selectedCamera = backCameras.firstWhere(
          (c) => c.name.toLowerCase().contains('ultra') || c.name.toLowerCase().contains('0.5'),
          orElse: () => backCameras.first,
        );
      }

      _cameraController = CameraController(
        selectedCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );

      await _cameraController!.initialize();

      // Configure hardware zoom: default to widest angle (minimum zoom level, e.g. 0.5x)
      try {
        final minZoom = await _cameraController!.getMinZoomLevel();
        final maxZoom = await _cameraController!.getMaxZoomLevel();
        _minZoom = minZoom;
        _maxZoom = maxZoom;
        _currentZoom = minZoom;
        await _cameraController!.setZoomLevel(minZoom);
      } catch (e) {
        debugPrint("Zoom level initialization fallback: $e");
      }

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
    if (!widget.isActive || _sensorListener != null) return;
    final sensorService = SensorService();
    sensorService.start();

    _sensorListener = () {
      if (!_isDragging && mounted) {
        // Sticky deadband: the sky is static, so ignore sensor noise below the
        // threshold; beyond it, follow the device continuously (no snapping).
        final h = _stickyAngle(_heading, sensorService.heading.value, _poseDeadbandDeg, wrap: true);
        final p = _stickyAngle(_pitch, sensorService.pitch.value, _poseDeadbandDeg);
        final r = _stickyAngle(_roll, sensorService.roll.value, _poseDeadbandDeg * 1.5);
        if (h != _heading || p != _pitch || r != _roll) {
          _heading = h;
          _pitch = p;
          _roll = r;
          _poseNotifier.value = CameraOrientation(
            h,
            p,
            r,
            SensorService.computeViewMatrix(h, p, r),
          );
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
    WidgetsBinding.instance.removeObserver(this);
    _pauseSensorsAndCamera();
    _poseNotifier.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (_) => _isDragging = true,
      onPanUpdate: (details) {
        _heading = (_heading - details.delta.dx * 0.25 + 360) % 360;
        _pitch = (_pitch + details.delta.dy * 0.25).clamp(-85.0, 85.0);
        _poseNotifier.value = CameraOrientation(
          _heading,
          _pitch,
          _roll,
          SensorService.computeViewMatrix(_heading, _pitch, _roll),
        );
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
                poseNotifier: _poseNotifier,
                heading: _heading,
                pitch: _pitch,
                roll: _roll,
                fovH: _cameraFov,
                viewMatrix: SensorService.computeViewMatrix(_heading, _pitch, _roll),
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

          // 4. Floating 3D Spherical Compass in AR mode
          if (_show3DCompass)
            Positioned(
              bottom: 24,
              left: 16,
              child: RepaintBoundary(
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
                            child: ValueListenableBuilder<CameraOrientation>(
                              valueListenable: _poseNotifier,
                              builder: (context, pose, _) {
                                return Compass3DSphere(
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
                                  heading: pose.heading,
                                  pitch: _expand3DCompass
                                      ? SensorService().compass3dPitch.value.clamp(15.0, 50.0)
                                      : 25.0,
                                  roll: _expand3DCompass
                                      ? SensorService().compass3dRoll.value * 0.25
                                      : 0.0,
                                  isMini: !_expand3DCompass,
                                );
                              },
                            ),
                          ),
                          Positioned(
                            bottom: 4,
                            left: 0,
                            right: 0,
                            child: ValueListenableBuilder<CameraOrientation>(
                              valueListenable: _poseNotifier,
                              builder: (context, pose, _) {
                                return Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      "${pose.heading.toStringAsFixed(0)}°",
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // 5. Compass Accuracy / Hard-iron Interference Warning Badge
          _buildAccuracyWarningBadge(),

          // 6. Manual Heading Trim / Align to Sun Controls
          _buildTrimControls(),
        ],
      ),
    );
  }

  Widget _buildAccuracyWarningBadge() {
    return ValueListenableBuilder<CompassAccuracy>(
      valueListenable: SensorService().compassAccuracy,
      builder: (context, accuracy, _) {
        if (accuracy == CompassAccuracy.high) {
          return const SizedBox.shrink();
        }
        final isUnreliable = accuracy == CompassAccuracy.unreliable;
        return Positioned(
          top: 16,
          left: 16,
          child: GestureDetector(
            onTap: () => _showCalibrationModal(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isUnreliable
                    ? const Color(0xE6EF4444)
                    : const Color(0xE6F59E0B),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(color: Colors.black45, blurRadius: 6),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isUnreliable ? Icons.sync_problem : Icons.rotate_right,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isUnreliable
                        ? (AppLocalizations.of(context)?.uncalibratedWave ?? "Uncalibrated • Wave ∞")
                        : (AppLocalizations.of(context)?.uncalibratedWave ?? "Low Accuracy • Wave ∞"),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTrimControls() {
    final l10n = AppLocalizations.of(context);
    final sensor = SensorService();
    return Positioned(
      top: 16,
      right: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Trim Toggle Pill
              ValueListenableBuilder<double>(
                valueListenable: sensor.calibrationOffset,
                builder: (context, offset, _) {
                  final hasOffset = offset.abs() > 0.05;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _showTrimControls = !_showTrimControls;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: hasOffset
                            ? const Color(0xCC0284C7)
                            : const Color(0xCC1E293B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: hasOffset
                              ? const Color(0xFF38BDF8)
                              : Colors.white24,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.tune, color: Colors.white, size: 14),
                          const SizedBox(width: 5),
                          Text(
                            hasOffset
                                ? "Trim: ${offset > 0 ? "+" : ""}${offset.toStringAsFixed(0)}°"
                                : "Trim",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 6),
              // Help / Figure-8 Dialog
              GestureDetector(
                onTap: () => _showCalibrationModal(context),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xCC1E293B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24, width: 1.0),
                  ),
                  child: const Icon(Icons.help_outline, color: Colors.white70, size: 14),
                ),
              ),
            ],
          ),
          if (_showTrimControls) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xF00F172A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.4), width: 1.0),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Align to Sun Button
                  GestureDetector(
                    onTap: () {
                      sensor.alignToKnownAzimuth(widget.sunPosition.azimuth);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Aligned heading to Sun azimuth (${widget.sunPosition.azimuth.toStringAsFixed(0)}°)"),
                          duration: const Duration(seconds: 2),
                          backgroundColor: const Color(0xFF0284C7),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFB703), width: 1.0),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wb_sunny, color: Color(0xFFFFB703), size: 14),
                          const SizedBox(width: 6),
                          Text(
                            l10n != null
                                ? l10n.alignToSunAngle(widget.sunPosition.azimuth.toStringAsFixed(0))
                                : "🎯 Align to Sun (${widget.sunPosition.azimuth.toStringAsFixed(0)}°)",
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Nudge Buttons
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNudgeBtn("-5°", () => sensor.nudgeCalibration(-5.0)),
                      const SizedBox(width: 4),
                      _buildNudgeBtn("-1°", () => sensor.nudgeCalibration(-1.0)),
                      const SizedBox(width: 4),
                      _buildNudgeBtn("+1°", () => sensor.nudgeCalibration(1.0)),
                      const SizedBox(width: 4),
                      _buildNudgeBtn("+5°", () => sensor.nudgeCalibration(5.0)),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => sensor.resetCalibration(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF334155),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text("0°", style: TextStyle(color: Colors.white70, fontSize: 10)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(color: Colors.white24, height: 1),
                  const SizedBox(height: 8),
                  // Wide Angle Camera FOV (Calibration)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.camera_alt, color: Color(0xFF38BDF8), size: 14),
                      const SizedBox(width: 6),
                      Text(
                        "Wide FOV: ${_cameraFov.toStringAsFixed(0)}°",
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 6),
                      if (_cameraFov >= 79.5)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text("Widest", style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                  SizedBox(
                    width: 200,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2.0,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        activeTrackColor: const Color(0xFF38BDF8),
                        inactiveTrackColor: Colors.white24,
                        thumbColor: const Color(0xFF38BDF8),
                      ),
                      child: Slider(
                        value: _cameraFov,
                        min: 50.0,
                        max: 80.0,
                        divisions: 30,
                        label: "${_cameraFov.toStringAsFixed(0)}°",
                        onChanged: (val) {
                          setState(() {
                            _cameraFov = val;
                          });
                        },
                      ),
                    ),
                  ),
                  if (_maxZoom > _minZoom) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.zoom_in, color: Color(0xFFFFB703), size: 14),
                        const SizedBox(width: 6),
                        Text(
                          "Zoom: ${_currentZoom.toStringAsFixed(1)}x",
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        if ((_currentZoom - _minZoom).abs() < 0.05)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD97706),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text("Widest", style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                    SizedBox(
                      width: 200,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2.0,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                          activeTrackColor: const Color(0xFFFFB703),
                          inactiveTrackColor: Colors.white24,
                          thumbColor: const Color(0xFFFFB703),
                        ),
                        child: Slider(
                          value: _currentZoom.clamp(_minZoom, _maxZoom),
                          min: _minZoom,
                          max: _maxZoom,
                          onChanged: (val) async {
                            setState(() {
                              _currentZoom = val;
                            });
                            try {
                              await _cameraController?.setZoomLevel(val);
                            } catch (_) {}
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNudgeBtn(String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white24, width: 0.8),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  void _showCalibrationModal(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.explore, color: Color(0xFF38BDF8), size: 24),
                    const SizedBox(width: 10),
                    Text(
                      l10n?.compassSensorCalibration ?? "Compass Sensor Calibration",
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white60),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.all_inclusive, color: Color(0xFFFFB703), size: 48),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.wavePhoneFigure8 ?? "Wave phone in a Figure-8 (∞) pattern",
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n?.figure8Instruction ?? "Hold your phone firmly and smoothly wave it through the air in an infinity (∞) shape for 5-10 seconds while rotating your wrist.",
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.figure8Note ?? "💡 Camera autofocus magnets and metal/magnetic cases can temporarily distort the Android magnetometer. Figure-8 movement allows Android to reset its sensor calibration matrix.",
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontStyle: FontStyle.italic),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ValueListenableBuilder<CompassAccuracy>(
                  valueListenable: SensorService().compassAccuracy,
                  builder: (context, acc, _) {
                    Color c = Colors.green;
                    String label = l10n?.accHigh ?? "High Accuracy (Calibrated)";
                    if (acc == CompassAccuracy.unreliable) {
                      c = Colors.redAccent;
                      label = l10n?.accUnreliable ?? "Unreliable (Wave phone in figure-8)";
                    } else if (acc == CompassAccuracy.low) {
                      c = Colors.orangeAccent;
                      label = l10n?.accLow ?? "Low Accuracy (Needs calibration)";
                    } else if (acc == CompassAccuracy.medium) {
                      c = Colors.amber;
                      label = l10n?.accMedium ?? "Medium Accuracy";
                    }
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            l10n != null ? l10n.sensorStatus(label) : "Sensor Status: $label",
                            style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF38BDF8),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(l10n?.calibDoneBtn ?? "Done", style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
  final ValueNotifier<CameraOrientation>? poseNotifier;
  final double heading;
  final double pitch;
  final double roll;
  final Matrix3? viewMatrix;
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
  final double fovH; // Horizontal field of view in degrees (default: 80.0° widest angle)

  // Precomputed camera basis vectors in ENU (East-North-Up) world frame
  double _fx = 0, _fy = 1, _fz = 0; // Forward optical axis
  double _rx = 1, _ry = 0, _rz = 0; // Camera Right vector
  double _ux = 0, _uy = 0, _uz = 1; // Camera Up vector

  double get currentHeading => poseNotifier?.value.heading ?? heading;
  double get currentPitch => poseNotifier?.value.pitch ?? pitch;
  double get currentRoll => poseNotifier?.value.roll ?? roll;

  AROverlayPainter({
    this.poseNotifier,
    required this.heading,
    required this.pitch,
    required this.roll,
    this.fovH = 80.0,
    this.viewMatrix,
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
  }) : super(repaint: poseNotifier) {
    _updateCameraFrame();
  }

  void _updateCameraFrame() {
    final curHeading = currentHeading;
    final curPitch = currentPitch;
    final curRoll = currentRoll;
    final vm = poseNotifier?.value.viewMatrix ?? viewMatrix;

    if (vm != null) {
      final r0 = vm.getRow(0);
      final r1 = vm.getRow(1);
      final r2 = vm.getRow(2);
      _rx = r0.x;
      _ry = r0.y;
      _rz = r0.z;
      _ux = r1.x;
      _uy = r1.y;
      _uz = r1.z;
      _fx = r2.x;
      _fy = r2.y;
      _fz = r2.z;
    } else {
      final hR = curHeading * math.pi / 180.0;
      final pR = curPitch * math.pi / 180.0;
      final rR = curRoll * math.pi / 180.0;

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
      const r0z = 0.0;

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
  }

  /// True 3D Pinhole Camera Perspective Projection from spherical coordinates.
  Offset? _project(double az, double alt, Size size) {
    final v = SkySphereService.sphericalToENU(az, alt);
    return _projectENU(v, size);
  }

  @visibleForTesting
  Offset? projectForTest(double az, double alt, Size size) => _project(az, alt, size);

  /// True 3D Pinhole Camera Perspective Projection from 3D ENU world coordinates.
  Offset? _projectENU(Vector3 v, Size size) {
    final xc = v.x * _rx + v.y * _ry + v.z * _rz;
    final yc = v.x * _ux + v.y * _uy + v.z * _uz;
    final zc = v.x * _fx + v.y * _fy + v.z * _fz;

    if (zc <= 0.05) return null;

    final fovHRad = fovH * math.pi / 180.0;
    final f = (size.width / 2.0) / math.tan(fovHRad / 2.0);

    final px = (size.width / 2.0) + (xc / zc) * f;
    final py = (size.height / 2.0) - (yc / zc) * f;

    if (px < -size.width * 2 || px > size.width * 3 ||
        py < -size.height * 2 || py > size.height * 3) {
      return null;
    }

    return Offset(px, py);
  }

  /// Construct a connected 2D Path from 3D ENU points, analytically clipped against the camera near plane.
  /// Eliminates per-segment Vector3 allocations and batches segments into a single Path.
  Path? buildClippedPolylinePath(
    List<Vector3> pointsENU,
    Size size, {
    double nearZ = 0.1,
  }) {
    if (pointsENU.length < 2) return null;

    final fovHRad = fovH * math.pi / 180.0;
    final f = (size.width / 2.0) / math.tan(fovHRad / 2.0);
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;

    final path = Path();
    bool hasSegments = false;
    bool inPath = false;

    for (int i = 0; i < pointsENU.length - 1; ++i) {
      final v1 = pointsENU[i];
      final v2 = pointsENU[i + 1];

      final x1 = v1.x * _rx + v1.y * _ry + v1.z * _rz;
      final y1 = v1.x * _ux + v1.y * _uy + v1.z * _uz;
      final z1 = v1.x * _fx + v1.y * _fy + v1.z * _fz;

      final x2 = v2.x * _rx + v2.y * _ry + v2.z * _rz;
      final y2 = v2.x * _ux + v2.y * _uy + v2.z * _uz;
      final z2 = v2.x * _fx + v2.y * _fy + v2.z * _fz;

      if (z1 < nearZ && z2 < nearZ) {
        // Both behind near plane
        inPath = false;
        continue;
      }

      if (z1 >= nearZ && z2 >= nearZ) {
        // Both in front of near plane
        final sx2 = cx + (x2 / z2) * f;
        final sy2 = cy - (y2 / z2) * f;
        if (inPath) {
          path.lineTo(sx2, sy2);
        } else {
          final sx1 = cx + (x1 / z1) * f;
          final sy1 = cy - (y1 / z1) * f;
          path.moveTo(sx1, sy1);
          path.lineTo(sx2, sy2);
          inPath = true;
        }
        hasSegments = true;
      } else if (z1 < nearZ && z2 >= nearZ) {
        // Entering visible half-space
        final t = (nearZ - z1) / (z2 - z1);
        final clipX = x1 + t * (x2 - x1);
        final clipY = y1 + t * (y2 - y1);
        final scx = cx + (clipX / nearZ) * f;
        final scy = cy - (clipY / nearZ) * f;
        final sx2 = cx + (x2 / z2) * f;
        final sy2 = cy - (y2 / z2) * f;

        path.moveTo(scx, scy);
        path.lineTo(sx2, sy2);
        inPath = true;
        hasSegments = true;
      } else {
        // Exiting visible half-space (z1 >= nearZ && z2 < nearZ)
        final t = (nearZ - z1) / (z2 - z1);
        final clipX = x1 + t * (x2 - x1);
        final clipY = y1 + t * (y2 - y1);
        final scx = cx + (clipX / nearZ) * f;
        final scy = cy - (clipY / nearZ) * f;

        if (inPath) {
          path.lineTo(scx, scy);
        } else {
          final sx1 = cx + (x1 / z1) * f;
          final sy1 = cy - (y1 / z1) * f;
          path.moveTo(sx1, sy1);
          path.lineTo(scx, scy);
        }
        inPath = false;
        hasSegments = true;
      }
    }

    return hasSegments ? path : null;
  }

  /// Draw a 3D line strip in ENU world coordinates clipped against the camera near plane.
  void _drawClippedPolyline(
    Canvas canvas,
    Size size,
    List<Vector3> pointsENU,
    Paint paint, {
    double nearZ = 0.1,
  }) {
    final path = buildClippedPolylinePath(pointsENU, size, nearZ: nearZ);
    if (path != null) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _updateCameraFrame();
    final skySphere = SkySphereService();
    if (skySphere.sunCurve.isEmpty && (sunTrajectory.isNotEmpty || moonTrajectory.isNotEmpty)) {
      skySphere.updateTrajectories(sunTrajectory, moonTrajectory);
    }

    if (showGrid) {
      _drawHorizonAndPitch(canvas, size);
      _drawCompassTape(canvas, size);
    }

    if (showSun && (skySphere.sunCurve.isNotEmpty || sunTrajectory.isNotEmpty)) {
      _drawTrajectory(
        canvas,
        size,
        skySphere.sunCurve,
        skySphere.sunHourlyMarkers,
        const Color(0xFFFFB703),
        true,
      );
    }

    if (showMoon && (skySphere.moonCurve.isNotEmpty || moonTrajectory.isNotEmpty)) {
      _drawTrajectory(
        canvas,
        size,
        skySphere.moonCurve,
        skySphere.moonHourlyMarkers,
        const Color(0xFF38BDF8),
        false,
      );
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
        _drawGalacticCore(canvas, size, milkyWay!.corePosition);
      }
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
      ..color = const Color(0x3338BDF8)
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke;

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
    final coreP = _project(core.azimuth, core.altitude, size);
    if (coreP == null) return;

    final opacity = milkyWayOpacity.clamp(0.05, 1.0);

    // Calculate cluster orientation along the galactic plane near the core
    double clusterAngle = 0.0;
    if (points.length >= 2) {
      final ptAhead = points[1];
      final ptBehind = points.length > 2 ? points[points.length - 2] : null;

      final pAhead = _project(ptAhead.azimuth, ptAhead.altitude, size);
      final pBehind = ptBehind != null ? _project(ptBehind.azimuth, ptBehind.altitude, size) : null;

      if (pAhead != null && pBehind != null && (pAhead - pBehind).distance < size.width * 0.8) {
        clusterAngle = math.atan2(pAhead.dy - pBehind.dy, pAhead.dx - pBehind.dx);
      } else if (pAhead != null && (pAhead - coreP).distance < size.width * 0.5) {
        clusterAngle = math.atan2(pAhead.dy - coreP.dy, pAhead.dx - coreP.dx);
      }
    }

    // Cluster dimensions based on camera FOV (~38° angular span of the core cluster in the sky)
    final imgW = milkyWayImage?.width.toDouble() ?? 800.0;
    final imgH = milkyWayImage?.height.toDouble() ?? 450.0;
    final aspect = imgW / imgH;

    const clusterAngularSpanDeg = 38.0;
    final clusterWidth = (clusterAngularSpanDeg / fovH) * size.width;
    final clusterHeight = clusterWidth / aspect;

    // Draw the galaxy cluster at the centered place of the galaxy only
    canvas.save();
    canvas.translate(coreP.dx, coreP.dy);
    canvas.rotate(clusterAngle);

    if (milkyWayImage != null) {
      final dstRect = Rect.fromCenter(
        center: Offset.zero,
        width: clusterWidth,
        height: clusterHeight,
      );
      final srcRect = Rect.fromLTWH(0, 0, imgW, imgH);

      final imgPaint = Paint()
        ..color = Colors.white.withValues(alpha: opacity)
        ..filterQuality = FilterQuality.high;

      canvas.drawImageRect(milkyWayImage!, srcRect, dstRect, imgPaint);
    } else {
      // Procedural luminous cluster fallback when image is loading or in headless tests
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD166).withValues(alpha: opacity * 0.7),
            const Color(0xFFA855F7).withValues(alpha: opacity * 0.4),
            const Color(0xFF38BDF8).withValues(alpha: opacity * 0.15),
            const Color(0x00000000),
          ],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ).createShader(Rect.fromCenter(center: Offset.zero, width: clusterWidth, height: clusterHeight));
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: clusterWidth, height: clusterHeight * 0.6),
        glowPaint,
      );
    }
    canvas.restore();

    // Clean text label neatly below the galaxy cluster
    final labelTp = TextPainter(
      text: TextSpan(
        text: "🌌 Milky Way Core\nAlt: ${core.altitude >= 0 ? "+" : ""}${core.altitude.toStringAsFixed(1)}° • Az: ${core.azimuth.toStringAsFixed(0)}°",
        style: TextStyle(
          color: const Color(0xFFF3E8FF).withValues(alpha: (opacity * 1.2).clamp(0.4, 0.95)),
          fontSize: 10,
          fontWeight: FontWeight.bold,
          shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    labelTp.paint(canvas, Offset(coreP.dx - labelTp.width / 2, coreP.dy + clusterHeight * 0.5 + 8));
  }

  void _drawMilkyWayArch(Canvas canvas, Size size, List<TrajectoryPointData> points) {
    if (points.isEmpty) return;

    // 1. Wide diffuse nebulous band (width ~25° of sky)
    final wideBandPaint = Paint()
      ..color = const Color(0xFF7C3AED).withValues(alpha: 0.12)
      ..strokeWidth = 48.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // 2. Mid purple glowing ribbon
    final glowPaint = Paint()
      ..color = const Color(0xFFA855F7).withValues(alpha: 0.25)
      ..strokeWidth = 18.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // 3. Crisp central galactic spine
    final spinePaint = Paint()
      ..color = const Color(0xFFE9D5FF).withValues(alpha: 0.75)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final starPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    final enuPoints = points.map((pt) => SkySphereService.sphericalToENU(pt.azimuth, pt.altitude)).toList();
    final path = buildClippedPolylinePath(enuPoints, size, nearZ: 0.1);
    if (path != null) {
      canvas.drawPath(path, wideBandPaint);
      canvas.drawPath(path, glowPaint);
      canvas.drawPath(path, spinePaint);
    }

    for (int idx = 0; idx < points.length; idx += 3) {
      final p = _project(points[idx].azimuth, points[idx].altitude, size);
      if (p != null) {
        canvas.drawCircle(p, 1.5, starPaint);
      }
    }
  }

  void _drawGalacticCore(Canvas canvas, Size size, CelestialPosition core) {
    final p = _project(core.azimuth, core.altitude, size);
    if (p == null) return;

    // Glowing core nebula without GPU MaskFilter blur
    final coreAura = Paint()
      ..color = const Color(0xFFA855F7).withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;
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
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.65)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final parallelPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.15)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final skySphere = SkySphereService();

    // 1. Horizon Ring (Alt = 0°)
    _drawClippedPolyline(canvas, size, skySphere.horizonRing, horizonPaint);

    // 2. Altitude Parallels (+15°, +30°, +45°, +60°, -15°, -30°)
    for (final ring in skySphere.altitudeRings) {
      _drawClippedPolyline(canvas, size, ring.points, parallelPaint);
      if (ring.altitude.abs() <= 45.0) {
        final p = _project(currentHeading, ring.altitude, size);
        if (p != null) {
          final tp = TextPainter(
            text: TextSpan(
              text: "${ring.altitude > 0 ? "+" : ""}${ring.altitude.toInt()}°",
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.35),
                fontSize: 10,
                fontFamily: 'monospace',
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(20, p.dy - 6));
        }
      }
    }

    final hCenter = _project(currentHeading, 0.0, size);
    if (hCenter != null) {
      final tp = TextPainter(
        text: const TextSpan(
          text: "HORIZON 0°",
          style: TextStyle(
            color: Color(0xFF38BDF8),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(16, hCenter.dy - 16));
    }
  }

  void _drawCompassTape(Canvas canvas, Size size) {
    final skySphere = SkySphereService();

    // 1. Compass ticks from cached sky sphere
    for (final tick in skySphere.compassTicks) {
      final p = _projectENU(tick.enu, size);
      if (p != null && p.dx >= 10 && p.dx <= size.width - 10 && p.dy >= 10 && p.dy <= size.height - 10) {
        final tickPaint = Paint()
          ..color = tick.isMajor ? Colors.white.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.2)
          ..strokeWidth = tick.isMajor ? 1.5 : 1.0;
        canvas.drawLine(
          Offset(p.dx, 32),
          Offset(p.dx, 32 + (tick.isMajor ? 12 : 6)),
          tickPaint,
        );

        if (tick.isMajor && tick.azimuth % 90 != 0) {
          final tp = TextPainter(
            text: TextSpan(
              text: "${tick.azimuth.toInt()}°",
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.4),
                fontSize: 9,
                fontFamily: 'monospace',
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(p.dx - tp.width / 2, 54));
        }
      }
    }

    // 2. Cardinal directions from cached geometry
    final cardinalColors = {
      'N': const Color(0xFFF43F5E),
      'E': const Color(0xFF38BDF8),
      'S': const Color(0xFFFFB703),
      'W': const Color(0xFF38BDF8),
    };

    for (final cd in skySphere.cardinalMarkers) {
      final p = _projectENU(cd.enu, size);
      if (p != null && p.dx >= 15 && p.dx <= size.width - 15 && p.dy >= 15 && p.dy <= size.height - 15) {
        final color = cardinalColors[cd.label] ?? Colors.white70;
        final tp = TextPainter(
          text: TextSpan(
            text: cd.label,
            style: TextStyle(
              color: color,
              fontWeight: cd.isMajor ? FontWeight.bold : FontWeight.w500,
              fontSize: cd.isMajor ? 13 : 11,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(p.dx - tp.width / 2, 16));
      }
    }
  }

  void _drawTrajectory(
    Canvas canvas,
    Size size,
    List<Vector3> curve,
    List<SkySphereMarker> markers,
    Color color,
    bool isSun,
  ) {
    if (curve.length < 2) return;

    final abovePaint = Paint()
      ..color = color
      ..strokeWidth = isSun ? 3.0 : 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..strokeWidth = isSun ? 8.0 : 6.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Draw batched clipped glow and main stroke using single Path
    final path = buildClippedPolylinePath(curve, size, nearZ: 0.1);
    if (path != null) {
      canvas.drawPath(path, glowPaint);
      canvas.drawPath(path, abovePaint);
    }

    // Hourly labels and dots on visible arc
    for (final marker in markers) {
      if (marker.isAboveHorizon) {
        final p = _projectENU(marker.enu, size);
        if (p != null &&
            p.dx >= -20 && p.dx <= size.width + 20 &&
            p.dy >= -20 && p.dy <= size.height + 20) {
          canvas.drawCircle(p, 3.5, Paint()..color = color);

          // Hourly badge on even hours
          if (marker.hour % 2 == 0) {
            final tp = TextPainter(
              text: TextSpan(
                text: marker.timeStr,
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

      // Glow halo without GPU MaskFilter blur
      final glowPaint = Paint()
        ..color = const Color(0xFFF59E0B).withValues(alpha: shower.isPeakToday ? 0.35 : 0.18)
        ..style = PaintingStyle.fill;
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
    if (poseNotifier != null) {
      return oldDelegate.fovH != fovH ||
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
    return oldDelegate.fovH != fovH ||
        oldDelegate.heading != heading ||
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
