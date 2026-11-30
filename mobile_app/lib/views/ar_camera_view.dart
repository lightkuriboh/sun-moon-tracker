import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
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
  final double compass3dHeading;
  final double compass3dPitch;
  final double compass3dRoll;

  const CameraOrientation(
    this.heading,
    this.pitch,
    this.roll,
    this.viewMatrix, {
    double? compass3dHeading,
    this.compass3dPitch = 25.0,
    this.compass3dRoll = 0.0,
  }) : compass3dHeading = compass3dHeading ?? heading;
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
  /// Natural human-eye / standard 1x smartphone lens long-edge FOV (degrees).
  static const double defaultNaturalFovLongDeg = 60.0;

  CameraController? _cameraController;
  bool _isCameraReady = false;
  bool _cameraInitializing = false;
  ui.Image? _milkyWayImage;
  double _cameraFov = defaultNaturalFovLongDeg;
  bool _isHardwareFov = false;
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _pinchBaseZoom = 1.0;

  // Pose state
  double _heading = 180.0;
  double _pitch = 10.0;
  double _roll = 0.0;
  bool _isDragging = false;
  Offset? _lastFocalPoint;
  bool get _show3DCompass => widget.show3DCompass;
  bool _expand3DCompass = false;
  bool _showTrimControls = false;

  late final ValueNotifier<CameraOrientation> _poseNotifier;
  late final ValueNotifier<CameraOrientation> _miniCompassNotifier;
  VoidCallback? _sensorListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialPose = CameraOrientation(
      _heading,
      _pitch,
      _roll,
      SensorService.computeViewMatrix(_heading, _pitch, _roll),
    );
    _poseNotifier = ValueNotifier<CameraOrientation>(initialPose);
    _miniCompassNotifier = ValueNotifier<CameraOrientation>(initialPose);
    SkySphereService().updateTrajectories(
      widget.sunTrajectory,
      widget.moonTrajectory,
    );
    // Defer camera hardware initialization until AR tab is actually active,
    // avoiding unnecessary battery drain and camera OIS magnet interference
    // when starting on the 3D Compass tab.
    if (widget.isActive) {
      _initCamera();
      _initSensors();
    }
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
      sensorService.pose.removeListener(_sensorListener!);
      sensorService.stop();
      _sensorListener = null;
    }
    if (_isCameraReady && _cameraController != null) {
      _cameraController!.pausePreview().catchError((_) {});
    }
  }

  void _resumeSensorsAndCamera() {
    _initSensors();
    if (_cameraController == null && !_cameraInitializing) {
      _initCamera();
    } else if (_isCameraReady && _cameraController != null) {
      _cameraController!.resumePreview().catchError((_) {});
    }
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
    if (_cameraInitializing || _cameraController != null) return;
    _cameraInitializing = true;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty || !mounted) return;

      // Select standard 1x main back camera for natural human-eye perspective
      // (avoiding distorted 0.5x ultra-wide lenses by default).
      final backCameras =
          cameras.where((c) => c.lensDirection == CameraLensDirection.back).toList();
      final CameraDescription selectedCamera =
          backCameras.isNotEmpty ? backCameras.first : cameras.first;

      // Query physical Camera2 / AVFoundation lens FOV if available
      final intrinsics = await SensorService.queryBackCameraIntrinsics(
        cameraId: selectedCamera.name,
      );
      if (intrinsics != null && intrinsics['fovLongDeg'] is num) {
        final hwFov = (intrinsics['fovLongDeg'] as num).toDouble();
        if (hwFov.isFinite && hwFov >= 40.0 && hwFov <= 85.0) {
          _cameraFov = hwFov;
          _isHardwareFov = true;
        }
      }

      if (!mounted) return;

      final controller = CameraController(
        selectedCamera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      _cameraController = controller;

      await controller.initialize();

      // Default hardware zoom to natural 1.0x (clamped to supported hardware range)
      try {
        final minZoom = await controller.getMinZoomLevel();
        final maxZoom = await controller.getMaxZoomLevel();
        _minZoom = minZoom;
        _maxZoom = maxZoom;
        final naturalZoom = 1.0.clamp(minZoom, maxZoom);
        _currentZoom = naturalZoom;
        await controller.setZoomLevel(naturalZoom);
      } catch (e) {
        debugPrint("Zoom level initialization fallback: $e");
      }

      if (!widget.isActive) {
        await controller.pausePreview().catchError((_) {});
      }

      if (mounted) {
        setState(() {
          _isCameraReady = true;
        });
      }
    } catch (e) {
      // Graceful fallback to virtual sky dome
      _isCameraReady = false;
    } finally {
      _cameraInitializing = false;
    }
  }

  void _initSensors() {
    if (!widget.isActive || _sensorListener != null) return;
    final sensorService = SensorService();
    sensorService.start();

    // Listen to the single atomic pose notifier (1 notification per display frame)
    _sensorListener = () {
      if (!_isDragging && mounted) {
        final snap = sensorService.pose.value;
        _heading = snap.heading;
        _pitch = snap.pitch;
        _roll = snap.roll;
        final camOrient = CameraOrientation(
          snap.heading,
          snap.pitch,
          snap.roll,
          snap.viewMatrix,
          compass3dHeading: snap.compass3dHeading,
          compass3dPitch: snap.compass3dPitch,
          compass3dRoll: snap.compass3dRoll,
        );
        _poseNotifier.value = camOrient;

        // Throttle mini 3D compass updates to ≥0.6° angular change to save CPU/GPU
        final prevMini = _miniCompassNotifier.value;
        final dH = SensorSmoother.shortestAngleDiff(
          camOrient.compass3dHeading,
          prevMini.compass3dHeading,
        ).abs();
        final dP = (camOrient.compass3dPitch - prevMini.compass3dPitch).abs();
        final dR = (camOrient.compass3dRoll - prevMini.compass3dRoll).abs();
        if (dH >= 0.6 || dP >= 0.6 || dR >= 0.8) {
          _miniCompassNotifier.value = camOrient;
        }
      }
    };
    sensorService.pose.addListener(_sensorListener!);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pauseSensorsAndCamera();
    _poseNotifier.dispose();
    _miniCompassNotifier.dispose();
    _cameraController?.dispose();
    super.dispose();
  }

  void _applyHardwareZoom(double zoom) {
    final clamped = zoom.clamp(_minZoom, _maxZoom);
    if ((clamped - _currentZoom).abs() < 0.01) return;
    setState(() {
      _currentZoom = clamped;
    });
    _cameraController?.setZoomLevel(clamped).catchError((_) {});
  }

  Widget _buildCoverCameraPreview() {
    final controller = _cameraController!;
    final previewSize = controller.value.previewSize;
    if (previewSize == null || previewSize.width <= 0 || previewSize.height <= 0) {
      return CameraPreview(controller);
    }
    final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
    final double pw = isPortrait
        ? math.min(previewSize.width, previewSize.height)
        : math.max(previewSize.width, previewSize.height);
    final double ph = isPortrait
        ? math.max(previewSize.width, previewSize.height)
        : math.min(previewSize.width, previewSize.height);

    return ClipRect(
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: pw,
            height: ph,
            child: CameraPreview(controller),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onScaleStart: (details) {
        _isDragging = true;
        _lastFocalPoint = details.focalPoint;
        _pinchBaseZoom = _currentZoom;
      },
      onScaleUpdate: (details) {
        if (details.pointerCount >= 2 && _maxZoom > _minZoom) {
          _applyHardwareZoom(_pinchBaseZoom * details.scale);
          return;
        }
        final prev = _lastFocalPoint;
        _lastFocalPoint = details.focalPoint;
        if (prev == null) return;
        final delta = details.focalPoint - prev;
        // Scale drag sensitivity by current zoom so zoomed panning stays smooth
        final degPerPx = 0.22 / _currentZoom.clamp(0.5, 10.0);
        if (SensorService().isAvailable.value) {
          // Live sensor mode: horizontal drag smoothly trims heading calibration
          // so alignment persists after releasing touch (matches Web PWA behavior).
          if (delta.dx.abs() > 0.05) {
            SensorService().nudgeCalibration(delta.dx * degPerPx);
          }
          return;
        }
        _heading = (_heading - delta.dx * degPerPx + 360.0) % 360.0;
        _pitch = (_pitch + delta.dy * degPerPx).clamp(-85.0, 85.0);
        final updated = CameraOrientation(
          _heading,
          _pitch,
          _roll,
          SensorService.computeViewMatrix(_heading, _pitch, _roll),
        );
        _poseNotifier.value = updated;
        _miniCompassNotifier.value = updated;
      },
      onScaleEnd: (_) {
        _isDragging = false;
        _lastFocalPoint = null;
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Aspect-Ratio-Preserving Cover-Fit Camera or Simulated Sky
          if (_isCameraReady && _cameraController != null)
            _buildCoverCameraPreview()
          else
            _buildSimulatedSky(),

          // 2. AR Celestial CustomPainter (repainted directly via _poseNotifier, zero build overhead)
          RepaintBoundary(
            child: CustomPaint(
              painter: AROverlayPainter(
                poseNotifier: _poseNotifier,
                heading: _heading,
                pitch: _pitch,
                roll: _roll,
                fovLong: _cameraFov,
                previewSize: _isCameraReady ? _cameraController?.value.previewSize : null,
                zoom: _currentZoom,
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

          // 4. Floating 3D Spherical Compass in AR mode (isolated RepaintBoundary + throttled notifier)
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
                              valueListenable: _miniCompassNotifier,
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
                                  heading: pose.compass3dHeading,
                                  pitch: _expand3DCompass
                                      ? pose.compass3dPitch.clamp(15.0, 50.0)
                                      : 25.0,
                                  roll: _expand3DCompass
                                      ? pose.compass3dRoll * 0.25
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
                              valueListenable: _miniCompassNotifier,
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

          // 6. Manual Heading Trim / Align to Sun / Lens FOV & Zoom Controls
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
                border: Border.all(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.4),
                  width: 1.0,
                ),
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
                          content: Text(
                            "Aligned heading to Sun azimuth (${widget.sunPosition.azimuth.toStringAsFixed(0)}°)",
                          ),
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
                  // Natural Camera Lens FOV Calibration
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.camera_alt, color: Color(0xFF38BDF8), size: 14),
                      const SizedBox(width: 6),
                      Text(
                        "Lens FOV: ${_cameraFov.toStringAsFixed(0)}°",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (_isHardwareFov)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            "Auto",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else if ((_cameraFov - defaultNaturalFovLongDeg).abs() < 1.0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0284C7),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            "Natural",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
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
                        value: _cameraFov.clamp(40.0, 85.0),
                        min: 40.0,
                        max: 85.0,
                        divisions: 45,
                        label: "${_cameraFov.toStringAsFixed(0)}°",
                        onChanged: (val) {
                          setState(() {
                            _cameraFov = val;
                            _isHardwareFov = false;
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
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if ((_currentZoom - 1.0).abs() < 0.08)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD97706),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              "1x Eye",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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
                          onChanged: _applyHardwareZoom,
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
                        l10n?.figure8Instruction ??
                            "Hold your phone firmly and smoothly wave it through the air in an infinity (∞) shape for 5-10 seconds while rotating your wrist.",
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.figure8Note ??
                            "💡 Camera autofocus magnets and metal/magnetic cases can temporarily distort the Android magnetometer. Figure-8 movement allows Android to reset its sensor calibration matrix.",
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

/// Bounded LRU-like cache for laid-out [TextPainter] objects to eliminate
/// 50–100 expensive `TextPainter.layout()` calls per AR frame.
class _TextPainterCache {
  static const int _maxEntries = 256;
  static final Map<String, TextPainter> _cache = <String, TextPainter>{};

  static TextPainter get(
    String key,
    String text,
    TextStyle style, {
    TextAlign textAlign = TextAlign.left,
  }) {
    final existing = _cache[key];
    if (existing != null) return existing;
    if (_cache.length >= _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    )..layout();
    _cache[key] = tp;
    return tp;
  }
}

/// Reusable 3D clipped vertex for Sutherland-Hodgman near-plane triangle clipping.
class _RibbonVert {
  final double xc;
  final double yc;
  final double zc;
  final double u;
  final double v;
  final double fade;

  const _RibbonVert(this.xc, this.yc, this.zc, this.u, this.v, this.fade);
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

  /// Horizontal FOV (degrees) used when [fovLong] is null (backward-compatible for golden tests).
  final double fovH;

  /// Long-edge optical FOV (degrees) matching cover-fit camera intrinsics (default 60° natural view).
  final double? fovLong;

  /// Physical camera preview dimensions when live camera is active.
  final Size? previewSize;

  /// Current camera zoom multiplier (scales focal length to keep overlays locked during zoom).
  final double zoom;

  // Cached ImageShader keyed by ui.Image identity to avoid per-frame shader allocations
  static ui.Image? _cachedShaderImage;
  static ui.ImageShader? _cachedMilkyWayShader;
  static final Paint _mwRibbonPaint = Paint()..blendMode = BlendMode.srcOver;

  // Reusable zero-allocation scratch buffers for 3D spherical Milky Way vertex batching
  static Float64List _mwCamX = Float64List(512);
  static Float64List _mwCamY = Float64List(512);
  static Float64List _mwCamZ = Float64List(512);
  static Float32List _mwPosBuf = Float32List(5184 * 2);
  static Float32List _mwUvBuf = Float32List(5184 * 2);
  static Int32List _mwColorBuf = Int32List(5184);

  // Reusable static paints for meteor radiants & offscreen pointers
  static final Paint _meteorStarburstPaint = Paint()
    ..color = const Color(0xFFFCD34D)
    ..style = PaintingStyle.fill;
  static final Paint _meteorStarStroke = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  static final Paint _meteorTrailPaint = Paint()
    ..color = const Color(0x99F59E0B)
    ..strokeWidth = 1.5
    ..style = PaintingStyle.stroke;
  static final Paint _meteorHaloPeakPaint = Paint()..color = const Color(0x59F59E0B);
  static final Paint _meteorHaloNormalPaint = Paint()..color = const Color(0x2EF59E0B);
  static final Paint _offscreenBorderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  static final Paint _offscreenArrowPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _dotReusablePaint = Paint()..style = PaintingStyle.fill;

  // Reusable static paints (zero per-frame Paint allocation in hot loops)
  static final Paint _horizonPaint = Paint()
    ..color = const Color(0xA638BDF8)
    ..strokeWidth = 2.0
    ..style = PaintingStyle.stroke;

  static final Paint _parallelPaint = Paint()
    ..color = const Color(0x26FFFFFF)
    ..strokeWidth = 1.0
    ..style = PaintingStyle.stroke;

  static final Paint _tickMajorPaint = Paint()
    ..color = const Color(0x80FFFFFF)
    ..strokeWidth = 1.5;

  static final Paint _tickMinorPaint = Paint()
    ..color = const Color(0x33FFFFFF)
    ..strokeWidth = 1.0;

  static final Paint _sunCorePaint = Paint()
    ..color = const Color(0xFFFFB703)
    ..strokeWidth = 3.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _sunGlowPaint = Paint()
    ..color = const Color(0x2EFFB703)
    ..strokeWidth = 8.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _moonCorePaint = Paint()
    ..color = const Color(0xFF38BDF8)
    ..strokeWidth = 2.5
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _moonGlowPaint = Paint()
    ..color = const Color(0x2E38BDF8)
    ..strokeWidth = 6.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _constellationLinePaint = Paint()
    ..color = const Color(0x997DD3FC)
    ..strokeWidth = 1.4
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _constellationGlowPaint = Paint()
    ..color = const Color(0x3338BDF8)
    ..strokeWidth = 3.2
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _starPaint = Paint()
    ..color = Colors.white
    ..style = PaintingStyle.fill;

  static final Paint _starGlowPaint = Paint()
    ..color = const Color(0x6638BDF8)
    ..style = PaintingStyle.fill;

  static final Paint _pillFillPaint = Paint()..color = const Color(0xCC0F172A);
  static final Paint _badgeFillPaint = Paint()..color = const Color(0xEE0B1120);
  static final Paint _constellationPillBorder = Paint()
    ..color = const Color(0x6638BDF8)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;

  static final Paint _mwWideBandPaint = Paint()
    ..color = const Color(0x1F7C3AED)
    ..strokeWidth = 48.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _mwGlowPaint = Paint()
    ..color = const Color(0x40A855F7)
    ..strokeWidth = 18.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _mwSpinePaint = Paint()
    ..color = const Color(0xBFE9D5FF)
    ..strokeWidth = 2.5
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static final Paint _mwStarPaint = Paint()
    ..color = const Color(0xD9FFFFFF)
    ..style = PaintingStyle.fill;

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
    this.fovH = 60.0,
    this.fovLong,
    this.previewSize,
    this.zoom = 1.0,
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

  /// Computes focal length in logical canvas pixels matching either:
  /// 1. Cover-cropped live camera preview with long-edge optical FOV [fovLong] * [zoom],
  /// 2. Virtual sky long-edge FOV [fovLong] * [zoom], or
  /// 3. Legacy short-edge [fovH] (used directly by cross-platform golden tests).
  double _computeFocalLength(Size size) {
    final effectiveZoom = zoom.clamp(0.4, 20.0);
    if (fovLong != null) {
      final fovRad = fovLong!.clamp(20.0, 120.0) * math.pi / 180.0;
      if (previewSize != null && previewSize!.width > 0 && previewSize!.height > 0) {
        final videoLong = math.max(previewSize!.width, previewSize!.height);
        final isPortraitCanvas = size.height >= size.width;
        final pw = isPortraitCanvas
            ? math.min(previewSize!.width, previewSize!.height)
            : math.max(previewSize!.width, previewSize!.height);
        final ph = isPortraitCanvas
            ? math.max(previewSize!.width, previewSize!.height)
            : math.min(previewSize!.width, previewSize!.height);
        final fVideo = (videoLong * 0.5) / math.tan(fovRad * 0.5);
        final coverScale = math.max(size.width / pw, size.height / ph);
        return fVideo * coverScale * effectiveZoom;
      }
      final longEdge = math.max(size.width, size.height);
      return ((longEdge * 0.5) / math.tan(fovRad * 0.5)) * effectiveZoom;
    }

    final fovHRad = fovH * math.pi / 180.0;
    return ((size.width * 0.5) / math.tan(fovHRad * 0.5)) * effectiveZoom;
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

      _fx = math.cos(pR) * math.sin(hR);
      _fy = math.cos(pR) * math.cos(hR);
      _fz = math.sin(pR);

      final u0x = -math.sin(pR) * math.sin(hR);
      final u0y = -math.sin(pR) * math.cos(hR);
      final u0z = math.cos(pR);

      final r0x = math.cos(hR);
      final r0y = -math.sin(hR);
      const r0z = 0.0;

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
  Offset? _project(double az, double alt, Size size, [double? cachedF]) {
    final v = SkySphereService.sphericalToENU(az, alt);
    return _projectENU(v, size, cachedF);
  }

  @visibleForTesting
  Offset? projectForTest(double az, double alt, Size size) => _project(az, alt, size);

  /// True 3D Pinhole Camera Perspective Projection from 3D ENU world coordinates.
  Offset? _projectENU(Vector3 v, Size size, [double? cachedF]) {
    final xc = v.x * _rx + v.y * _ry + v.z * _rz;
    final yc = v.x * _ux + v.y * _uy + v.z * _uz;
    final zc = v.x * _fx + v.y * _fy + v.z * _fz;

    if (zc <= 0.05) return null;

    final f = cachedF ?? _computeFocalLength(size);

    final px = (size.width * 0.5) + (xc / zc) * f;
    final py = (size.height * 0.5) - (yc / zc) * f;

    if (px < -size.width * 2 || px > size.width * 3 ||
        py < -size.height * 2 || py > size.height * 3) {
      return null;
    }

    return Offset(px, py);
  }

  /// Construct a connected 2D Path from 3D ENU points, analytically clipped against the camera near plane.
  Path? buildClippedPolylinePath(
    List<Vector3> pointsENU,
    Size size, {
    double nearZ = 0.1,
    double? cachedF,
  }) {
    if (pointsENU.length < 2) return null;

    final f = cachedF ?? _computeFocalLength(size);
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;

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
        inPath = false;
        continue;
      }

      if (z1 >= nearZ && z2 >= nearZ) {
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

  void _drawClippedPolyline(
    Canvas canvas,
    Size size,
    List<Vector3> pointsENU,
    Paint paint, {
    double nearZ = 0.1,
    double? cachedF,
  }) {
    final path = buildClippedPolylinePath(pointsENU, size, nearZ: nearZ, cachedF: cachedF);
    if (path != null) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      _paintClipped(canvas, size);
    } finally {
      canvas.restore();
    }
  }

  void _paintClipped(Canvas canvas, Size size) {
    _updateCameraFrame();
    final f = _computeFocalLength(size);
    final skySphere = SkySphereService();
    if (skySphere.sunCurve.isEmpty && (sunTrajectory.isNotEmpty || moonTrajectory.isNotEmpty)) {
      skySphere.updateTrajectories(sunTrajectory, moonTrajectory);
    }

    // 1. Render Milky Way first so stars, constellations, trajectories, and HUD stay crisp on top
    if (showMilkyWay && milkyWay != null) {
      final mesh = skySphere.getMilkyWayMesh(milkyWay!);
      if (milkyWayMode == MilkyWayDisplayMode.virtual) {
        _drawMilkyWayVirtual(canvas, size, f, mesh, milkyWay!.corePosition);
      } else {
        _drawMilkyWayArch(canvas, size, f, mesh);
        _drawGalacticCore(canvas, size, f, mesh.coreENU, milkyWay!.corePosition);
      }
    }

    // 2. Horizon, altitude rings, and top compass tape
    if (showGrid) {
      _drawHorizonAndPitch(canvas, size, f);
      _drawCompassTape(canvas, size, f);
    }

    // 3. Constellations (precomputed ENU vectors + batched near-plane clipped lines)
    if (showConstellations && constellations != null && constellations!.isNotEmpty) {
      final cachedConstellations = skySphere.getConstellationsENU(constellations!);
      _drawConstellations(canvas, size, f, cachedConstellations);
    }

    // 4. Sun & Moon trajectories
    if (showSun && (skySphere.sunCurve.isNotEmpty || sunTrajectory.isNotEmpty)) {
      _drawTrajectory(
        canvas,
        size,
        f,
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
        f,
        skySphere.moonCurve,
        skySphere.moonHourlyMarkers,
        const Color(0xFF38BDF8),
        false,
      );
    }

    // 5. Current Sun & Moon discs + offscreen directional arrows (with Galactic Core pointer)
    if (showSun) {
      _drawCurrentMarker(canvas, size, f, sunPosition, const Color(0xFFFFB703), "Sun", true);
      _drawOffscreenPointer(canvas, size, f, sunPosition, const Color(0xFFFFB703), "Sun", "☀️");
    }

    if (showMoon) {
      _drawCurrentMarker(canvas, size, f, moonPosition, const Color(0xFF38BDF8), "Moon", false);
      _drawOffscreenPointer(canvas, size, f, moonPosition, const Color(0xFF38BDF8), "Moon", "🌙");
    }

    if (showMilkyWay && milkyWay != null && milkyWay!.isCoreAboveHorizon) {
      _drawOffscreenPointer(
        canvas,
        size,
        f,
        milkyWay!.corePosition,
        const Color(0xFFC084FC),
        "MW Core",
        "🌌",
      );
    }

    // 6. Active meteor shower radiants
    if (showMeteors && meteorShowers != null) {
      _drawMeteorShowers(canvas, size, f, meteorShowers!);
    }
  }

  void _drawConstellations(
    Canvas canvas,
    Size size,
    double f,
    List<CachedConstellationENU> cachedList,
  ) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    const nearZ = 0.1;

    final batchedLines = Path();
    bool hasLines = false;
    final projectedConstellations = <(ConstellationData, Vector3, Float64List, Float64List, List<bool>)>[];

    // Pass 1: Project visible constellations and batch all clipped asterism lines
    for (final entry in cachedList) {
      final c = entry.data;
      final starVecs = entry.starENU;

      // Coarse frustum cone culling around constellation centroid
      final centerDot = entry.centerENU.x * _fx +
          entry.centerENU.y * _fy +
          entry.centerENU.z * _fz;
      if (centerDot < -0.5) continue;

      final nStars = starVecs.length;
      final camX = Float64List(nStars);
      final camY = Float64List(nStars);
      final camZ = Float64List(nStars);
      final scrX = Float64List(nStars);
      final scrY = Float64List(nStars);
      final vis = List<bool>.filled(nStars, false);

      for (int i = 0; i < nStars; i++) {
        final v = starVecs[i];
        final xc = v.x * _rx + v.y * _ry + v.z * _rz;
        final yc = v.x * _ux + v.y * _uy + v.z * _uz;
        final zc = v.x * _fx + v.y * _fy + v.z * _fz;
        camX[i] = xc;
        camY[i] = yc;
        camZ[i] = zc;
        if (zc >= nearZ) {
          scrX[i] = cx + (xc / zc) * f;
          scrY[i] = cy - (yc / zc) * f;
          vis[i] = true;
        }
      }

      for (final line in c.lines) {
        if (line.length < 2) continue;
        final iA = line[0];
        final iB = line[1];
        if (iA >= nStars || iB >= nStars) continue;
        final z1 = camZ[iA];
        final z2 = camZ[iB];
        if (z1 < nearZ && z2 < nearZ) continue;

        double sx1, sy1, sx2, sy2;
        if (z1 >= nearZ && z2 >= nearZ) {
          sx1 = scrX[iA];
          sy1 = scrY[iA];
          sx2 = scrX[iB];
          sy2 = scrY[iB];
        } else {
          final t = (nearZ - z1) / (z2 - z1);
          final clipX = camX[iA] + t * (camX[iB] - camX[iA]);
          final clipY = camY[iA] + t * (camY[iB] - camY[iA]);
          final scx = cx + (clipX / nearZ) * f;
          final scy = cy - (clipY / nearZ) * f;
          if (z1 >= nearZ) {
            sx1 = scrX[iA];
            sy1 = scrY[iA];
            sx2 = scx;
            sy2 = scy;
          } else {
            sx1 = scx;
            sy1 = scy;
            sx2 = scrX[iB];
            sy2 = scrY[iB];
          }
        }
        batchedLines.moveTo(sx1, sy1);
        batchedLines.lineTo(sx2, sy2);
        hasLines = true;
      }

      projectedConstellations.add((c, entry.centerENU, scrX, scrY, vis));
    }

    // Draw batched asterism lines FIRST so stars and constellation pills stay crisp on top
    if (hasLines) {
      canvas.drawPath(batchedLines, _constellationGlowPaint);
      canvas.drawPath(batchedLines, _constellationLinePaint);
    }

    // Pass 2: Draw star nodes, bright star labels, and constellation name pills on top
    for (final item in projectedConstellations) {
      final c = item.$1;
      final centerENU = item.$2;
      final scrX = item.$3;
      final scrY = item.$4;
      final vis = item.$5;
      final nStars = c.stars.length;

      for (int i = 0; i < nStars; i++) {
        if (!vis[i]) continue;
        final px = scrX[i];
        final py = scrY[i];
        if (px < -20 || px > size.width + 20 || py < -20 || py > size.height + 20) {
          continue;
        }
        final p = Offset(px, py);
        final star = c.stars[i];
        final nodeRadius = (4.2 - star.magnitude * 0.55).clamp(1.8, 4.5);

        if (star.magnitude < 2.0) {
          canvas.drawCircle(p, nodeRadius + 2.8, _starGlowPaint);
        }
        canvas.drawCircle(p, nodeRadius, _starPaint);

        if (star.magnitude < 1.5) {
          final tp = _TextPainterCache.get(
            'star:${star.name}',
            star.name,
            const TextStyle(
              color: Color(0xD9FFFFFF),
              fontSize: 9,
              fontWeight: FontWeight.w500,
              shadows: [Shadow(color: Colors.black, blurRadius: 3)],
            ),
          );
          tp.paint(canvas, Offset(px + nodeRadius + 3, py - 6));
        }
      }

      final centerP = _projectENU(centerENU, size, f);
      if (centerP != null &&
          centerP.dx >= 0 &&
          centerP.dx <= size.width &&
          centerP.dy >= 0 &&
          centerP.dy <= size.height) {
        final tp = _TextPainterCache.get(
          'const:${c.id}:${c.name}',
          "✨ ${c.name}",
          const TextStyle(
            color: Color(0xFFBAE6FD),
            fontSize: 11,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        );

        final pillRect = Rect.fromCenter(
          center: Offset(centerP.dx, centerP.dy - 12),
          width: tp.width + 12,
          height: tp.height + 6,
        );

        final rrect = RRect.fromRectAndRadius(pillRect, const Radius.circular(6));
        canvas.drawRRect(rrect, _pillFillPaint);
        canvas.drawRRect(rrect, _constellationPillBorder);
        tp.paint(canvas, Offset(pillRect.left + 6, pillRect.top + 3));
      }
    }
  }

  /// Projects the 360° Milky Way Galactic Panorama onto the 3D celestial sphere
  /// as a near-plane-clipped textured spherical ribbon using [canvas.drawVertices]
  /// with additive screen blending (zero rectangular edges, curves naturally across
  /// the entire sky dome even when the Galactic Core is off-screen).
  void _drawMilkyWayVirtual(
    Canvas canvas,
    Size size,
    double f,
    MilkyWayRibbonMesh mesh,
    CelestialPosition core,
  ) {
    final opacity = milkyWayOpacity.clamp(0.05, 1.0);
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    const nearZ = 0.12;

    if (milkyWayImage != null) {
      final img = milkyWayImage!;
      final imgW = img.width.toDouble();
      final imgH = img.height.toDouble();

      if (!identical(_cachedShaderImage, img) || _cachedMilkyWayShader == null) {
        _cachedShaderImage = img;
        _cachedMilkyWayShader = ui.ImageShader(
          img,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        );
      }

      final cols = mesh.cols;
      final rows = mesh.rows;
      final total = cols * rows;
      final maxVerts = (cols - 1) * (rows - 1) * 12;

      // Grow reusable scratch buffers only if mesh resolution increases (zero per-frame alloc)
      if (_mwCamX.length < total) {
        _mwCamX = Float64List(total);
        _mwCamY = Float64List(total);
        _mwCamZ = Float64List(total);
      }
      if (_mwColorBuf.length < maxVerts) {
        _mwPosBuf = Float32List(maxVerts * 2);
        _mwUvBuf = Float32List(maxVerts * 2);
        _mwColorBuf = Int32List(maxVerts);
      }

      final camX = _mwCamX;
      final camY = _mwCamY;
      final camZ = _mwCamZ;
      for (int i = 0; i < total; i++) {
        final ex = mesh.enuX[i];
        final ey = mesh.enuY[i];
        final ez = mesh.enuZ[i];
        camX[i] = ex * _rx + ey * _ry + ez * _rz;
        camY[i] = ex * _ux + ey * _uy + ez * _uz;
        camZ[i] = ex * _fx + ey * _fy + ez * _fz;
      }

      final posBuf = _mwPosBuf;
      final uvBuf = _mwUvBuf;
      final colorBuf = _mwColorBuf;
      int vertCount = 0;

      void emitScreenVertex(_RibbonVert v) {
        final pIdx = vertCount * 2;
        posBuf[pIdx] = cx + (v.xc / v.zc) * f;
        posBuf[pIdx + 1] = cy - (v.yc / v.zc) * f;
        uvBuf[pIdx] = v.u * imgW;
        uvBuf[pIdx + 1] = v.v * imgH;
        // Modulate texture alpha by (opacity * horizonFade) while preserving full RGB chroma
        // so cosmic core gold, indigo arms, and dark Great Rift dust lanes render richly
        // over both dark night skies and bright daytime scouting previews.
        final a = (opacity * v.fade * 255.0).round().clamp(0, 255);
        colorBuf[vertCount] = (a << 24) | 0x00FFFFFF;
        vertCount++;
      }

      _RibbonVert interpNear(_RibbonVert a, _RibbonVert b) {
        final t = (nearZ - a.zc) / (b.zc - a.zc);
        return _RibbonVert(
          a.xc + t * (b.xc - a.xc),
          a.yc + t * (b.yc - a.yc),
          nearZ,
          a.u + t * (b.u - a.u),
          a.v + t * (b.v - a.v),
          a.fade + t * (b.fade - a.fade),
        );
      }

      void emitClippedTriangle(_RibbonVert v0, _RibbonVert v1, _RibbonVert v2) {
        final in0 = v0.zc >= nearZ;
        final in1 = v1.zc >= nearZ;
        final in2 = v2.zc >= nearZ;
        final count = (in0 ? 1 : 0) + (in1 ? 1 : 0) + (in2 ? 1 : 0);
        if (count == 0) return;

        if (count == 3) {
          // Quick off-screen bounding reject
          final x0 = cx + (v0.xc / v0.zc) * f;
          final x1 = cx + (v1.xc / v1.zc) * f;
          final x2 = cx + (v2.xc / v2.zc) * f;
          if ((x0 < -size.width && x1 < -size.width && x2 < -size.width) ||
              (x0 > size.width * 2 && x1 > size.width * 2 && x2 > size.width * 2)) {
            return;
          }
          final y0 = cy - (v0.yc / v0.zc) * f;
          final y1 = cy - (v1.yc / v1.zc) * f;
          final y2 = cy - (v2.yc / v2.zc) * f;
          if ((y0 < -size.height && y1 < -size.height && y2 < -size.height) ||
              (y0 > size.height * 2 && y1 > size.height * 2 && y2 > size.height * 2)) {
            return;
          }
          emitScreenVertex(v0);
          emitScreenVertex(v1);
          emitScreenVertex(v2);
          return;
        }

        if (count == 1) {
          final _RibbonVert a, b, c;
          if (in0) {
            a = v0; b = v1; c = v2;
          } else if (in1) {
            a = v1; b = v2; c = v0;
          } else {
            a = v2; b = v0; c = v1;
          }
          emitScreenVertex(a);
          emitScreenVertex(interpNear(a, b));
          emitScreenVertex(interpNear(a, c));
        } else {
          // count == 2: clip into 2 triangles
          final _RibbonVert a, b, c; // a and b inside, c behind
          if (!in0) {
            a = v1; b = v2; c = v0;
          } else if (!in1) {
            a = v2; b = v0; c = v1;
          } else {
            a = v0; b = v1; c = v2;
          }
          final ac = interpNear(a, c);
          final bc = interpNear(b, c);
          emitScreenVertex(a);
          emitScreenVertex(b);
          emitScreenVertex(bc);
          emitScreenVertex(a);
          emitScreenVertex(bc);
          emitScreenVertex(ac);
        }
      }

      _RibbonVert vertAt(int idx) => _RibbonVert(
            camX[idx],
            camY[idx],
            camZ[idx],
            mesh.uNorm[idx],
            mesh.vNorm[idx],
            mesh.horizonFade[idx],
          );

      for (int i = 0; i < cols - 1; i++) {
        for (int j = 0; j < rows - 1; j++) {
          final i00 = i * rows + j;
          final i10 = (i + 1) * rows + j;
          final i01 = i * rows + (j + 1);
          final i11 = (i + 1) * rows + (j + 1);

          if (camZ[i00] < nearZ &&
              camZ[i10] < nearZ &&
              camZ[i01] < nearZ &&
              camZ[i11] < nearZ) {
            continue;
          }

          final v00 = vertAt(i00);
          final v10 = vertAt(i10);
          final v01 = vertAt(i01);
          final v11 = vertAt(i11);

          emitClippedTriangle(v00, v10, v11);
          emitClippedTriangle(v00, v11, v01);
        }
      }

      if (vertCount > 0) {
        final vertices = ui.Vertices.raw(
          VertexMode.triangles,
          Float32List.sublistView(posBuf, 0, vertCount * 2),
          textureCoordinates: Float32List.sublistView(uvBuf, 0, vertCount * 2),
          colors: Int32List.sublistView(colorBuf, 0, vertCount),
        );
        _mwRibbonPaint.shader = _cachedMilkyWayShader;
        try {
          canvas.drawVertices(vertices, BlendMode.modulate, _mwRibbonPaint);
        } finally {
          vertices.dispose();
        }
      }
    } else {
      // Procedural 3D galactic arch fallback (used while asset loads or in headless tests)
      final path = buildClippedPolylinePath(mesh.planeCurveENU, size, nearZ: 0.12, cachedF: f);
      if (path != null) {
        final bandW = (f * 0.28).clamp(32.0, 140.0);
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF6366F1).withValues(alpha: opacity * 0.16)
            ..strokeWidth = bandW
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..blendMode = BlendMode.screen,
        );
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFFC084FC).withValues(alpha: opacity * 0.24)
            ..strokeWidth = bandW * 0.45
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..blendMode = BlendMode.screen,
        );
      }
      final coreP = _projectENU(mesh.coreENU, size, f);
      if (coreP != null) {
        final r = (f * 0.22).clamp(40.0, 160.0);
        final glowPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFD166).withValues(alpha: opacity * 0.55),
              const Color(0xFFA855F7).withValues(alpha: opacity * 0.28),
              const Color(0x00000000),
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(Rect.fromCircle(center: coreP, radius: r))
          ..blendMode = BlendMode.screen;
        canvas.drawCircle(coreP, r, glowPaint);
      }
    }

    // Subtle Galactic Core marker & label when Sagittarius A* is in view
    final coreP = _projectENU(mesh.coreENU, size, f);
    if (coreP != null &&
        coreP.dx >= -40 &&
        coreP.dx <= size.width + 40 &&
        coreP.dy >= -40 &&
        coreP.dy <= size.height + 40) {
      final ringPaint = Paint()
        ..color = const Color(0xFFFFE4B5).withValues(alpha: (opacity * 0.7).clamp(0.25, 0.7))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(coreP, 10, ringPaint);

      final coreStatus = core.altitude >= 0 ? "" : " (Below)";
      final labelText =
          "🌌 Milky Way Core$coreStatus\nAlt: ${core.altitude >= 0 ? "+" : ""}${core.altitude.toStringAsFixed(1)}° • Az: ${core.azimuth.toStringAsFixed(0)}°";
      final labelTp = _TextPainterCache.get(
        'mwcore:$labelText:${(opacity * 10).round()}',
        labelText,
        TextStyle(
          color: const Color(0xFFF3E8FF).withValues(alpha: (opacity * 1.2).clamp(0.75, 0.98)),
          fontSize: 10,
          fontWeight: FontWeight.bold,
          shadows: const [Shadow(color: Colors.black, blurRadius: 4)],
        ),
        textAlign: TextAlign.center,
      );
      final pillRect = Rect.fromCenter(
        center: Offset(coreP.dx, coreP.dy + 16 + labelTp.height * 0.5),
        width: labelTp.width + 12,
        height: labelTp.height + 6,
      );
      final pillRRect = RRect.fromRectAndRadius(pillRect, const Radius.circular(6));
      canvas.drawRRect(pillRRect, _pillFillPaint);
      canvas.drawRRect(
        pillRRect,
        Paint()
          ..color = const Color(0x80C084FC)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      labelTp.paint(canvas, Offset(coreP.dx - labelTp.width * 0.5, coreP.dy + 16));
    }
  }

  void _drawMilkyWayArch(Canvas canvas, Size size, double f, MilkyWayRibbonMesh mesh) {
    final enuPoints = mesh.planeCurveENU;
    if (enuPoints.isEmpty) return;

    final path = buildClippedPolylinePath(enuPoints, size, nearZ: 0.1, cachedF: f);
    if (path != null) {
      canvas.drawPath(path, _mwWideBandPaint);
      canvas.drawPath(path, _mwGlowPaint);
      canvas.drawPath(path, _mwSpinePaint);
    }

    for (int idx = 0; idx < enuPoints.length; idx += 3) {
      final p = _projectENU(enuPoints[idx], size, f);
      if (p != null) {
        canvas.drawCircle(p, 1.5, _mwStarPaint);
      }
    }
  }

  void _drawGalacticCore(
    Canvas canvas,
    Size size,
    double f,
    Vector3 coreENU,
    CelestialPosition core,
  ) {
    final p = _projectENU(coreENU, size, f);
    if (p == null) return;

    canvas.drawCircle(p, 24, Paint()..color = const Color(0x40A855F7));
    canvas.drawCircle(p, 9, Paint()..color = const Color(0xFFE9D5FF));
    canvas.drawCircle(
      p,
      9,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final reticlePaint = Paint()
      ..color = const Color(0xB3C084FC)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(p.dx - 16, p.dy), Offset(p.dx - 11, p.dy), reticlePaint);
    canvas.drawLine(Offset(p.dx + 11, p.dy), Offset(p.dx + 16, p.dy), reticlePaint);
    canvas.drawLine(Offset(p.dx, p.dy - 16), Offset(p.dx, p.dy - 11), reticlePaint);
    canvas.drawLine(Offset(p.dx, p.dy + 11), Offset(p.dx, p.dy + 16), reticlePaint);

    final labelText =
        "🌌 Milky Way Core\nAlt: ${core.altitude >= 0 ? "+" : ""}${core.altitude.toStringAsFixed(1)}° • Az: ${core.azimuth.toStringAsFixed(0)}°";
    final tp = _TextPainterCache.get(
      'mwline:$labelText',
      labelText,
      const TextStyle(
        color: Color(0xFFF3E8FF),
        fontSize: 11,
        fontWeight: FontWeight.bold,
        shadows: [Shadow(color: Colors.black, blurRadius: 6)],
      ),
      textAlign: TextAlign.center,
    );
    tp.paint(canvas, Offset(p.dx - tp.width * 0.5, p.dy + 16));
  }

  void _drawHorizonAndPitch(Canvas canvas, Size size, double f) {
    final skySphere = SkySphereService();

    // 1. Horizon Ring (Alt = 0°)
    _drawClippedPolyline(canvas, size, skySphere.horizonRing, _horizonPaint, cachedF: f);

    // 2. Altitude Parallels (+15°, +30°, +45°, +60°, +75°, -15°, -30°)
    for (final ring in skySphere.altitudeRings) {
      _drawClippedPolyline(canvas, size, ring.points, _parallelPaint, cachedF: f);
      if (ring.altitude.abs() <= 45.0) {
        final p = _project(currentHeading, ring.altitude, size, f);
        if (p != null && p.dy >= 24 && p.dy <= size.height - 20) {
          final label = "${ring.altitude > 0 ? "+" : ""}${ring.altitude.toInt()}°";
          final tp = _TextPainterCache.get(
            'alt:$label',
            label,
            const TextStyle(
              color: Color(0x59FFFFFF),
              fontSize: 10,
              fontFamily: 'monospace',
            ),
          );
          tp.paint(canvas, Offset(18, p.dy - 6));
        }
      }
    }

    final hCenter = _project(currentHeading, 0.0, size, f);
    if (hCenter != null && hCenter.dy >= 24 && hCenter.dy <= size.height - 16) {
      final tp = _TextPainterCache.get(
        'horizon_label',
        "HORIZON 0°",
        const TextStyle(
          color: Color(0xFF38BDF8),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      );
      tp.paint(canvas, Offset(16, hCenter.dy - 16));
    }
  }

  /// Top azimuth compass tape that stays visible at all sky elevation angles
  /// (instead of vanishing whenever the horizon drops below the bottom of the screen).
  void _drawCompassTape(Canvas canvas, Size size, double f) {
    final cx = size.width * 0.5;
    final curH = currentHeading;
    final halfSpanDeg = (math.atan((size.width * 0.5) / f) * 180.0 / math.pi + 8.0).clamp(25.0, 65.0);

    // 1. Degree ticks every 5° across visible azimuth window
    for (int az = 0; az < 360; az += 5) {
      final dAz = SensorSmoother.shortestAngleDiff(az.toDouble(), curH);
      if (dAz.abs() > halfSpanDeg) continue;

      final px = cx + f * math.tan(dAz * math.pi / 180.0);
      if (px < 10 || px > size.width - 10) continue;

      final isMajor = az % 30 == 0;
      canvas.drawLine(
        Offset(px, 32),
        Offset(px, 32 + (isMajor ? 12 : 6)),
        isMajor ? _tickMajorPaint : _tickMinorPaint,
      );

      if (isMajor && az % 90 != 0) {
        final label = "$az°";
        final tp = _TextPainterCache.get(
          'tick:$label',
          label,
          const TextStyle(
            color: Color(0x66FFFFFF),
            fontSize: 9,
            fontFamily: 'monospace',
          ),
        );
        tp.paint(canvas, Offset(px - tp.width * 0.5, 48));
      }
    }

    // 2. Cardinal & intercardinal labels
    const cardinalColors = {
      'N': Color(0xFFF43F5E),
      'E': Color(0xFF38BDF8),
      'S': Color(0xFFFFB703),
      'W': Color(0xFF38BDF8),
    };

    for (final cd in SkySphereService().cardinalMarkers) {
      final dAz = SensorSmoother.shortestAngleDiff(cd.azimuth, curH);
      if (dAz.abs() > halfSpanDeg) continue;

      final px = cx + f * math.tan(dAz * math.pi / 180.0);
      if (px < 15 || px > size.width - 15) continue;

      final color = cardinalColors[cd.label] ?? Colors.white70;
      final tp = _TextPainterCache.get(
        'card:${cd.label}',
        cd.label,
        TextStyle(
          color: color,
          fontWeight: cd.isMajor ? FontWeight.bold : FontWeight.w500,
          fontSize: cd.isMajor ? 13 : 11,
        ),
      );
      tp.paint(canvas, Offset(px - tp.width * 0.5, 14));
    }
  }

  void _drawTrajectory(
    Canvas canvas,
    Size size,
    double f,
    List<Vector3> curve,
    List<SkySphereMarker> markers,
    Color color,
    bool isSun,
  ) {
    if (curve.length < 2) return;

    final path = buildClippedPolylinePath(curve, size, nearZ: 0.1, cachedF: f);
    if (path != null) {
      canvas.drawPath(path, isSun ? _sunGlowPaint : _moonGlowPaint);
      canvas.drawPath(path, isSun ? _sunCorePaint : _moonCorePaint);
    }

    _dotReusablePaint.color = color;
    final activeBody = isSun ? sunPosition : moonPosition;
    final bodyScreen = _project(activeBody.azimuth, activeBody.altitude, size, f);

    for (final marker in markers) {
      if (marker.isAboveHorizon) {
        final p = _projectENU(marker.enu, size, f);
        if (p != null &&
            p.dx >= -20 &&
            p.dx <= size.width + 20 &&
            p.dy >= -20 &&
            p.dy <= size.height + 20) {
          canvas.drawCircle(p, 3.5, _dotReusablePaint);

          final tooCloseToBody = bodyScreen != null && (p - bodyScreen).distance < 46.0;
          if (marker.hour % 2 == 0 && !tooCloseToBody) {
            final tp = _TextPainterCache.get(
              'hr:${marker.timeStr}',
              marker.timeStr,
              const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
              ),
            );

            final rect = Rect.fromCenter(
              center: Offset(p.dx, p.dy - 14),
              width: tp.width + 6,
              height: tp.height + 4,
            );
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect, const Radius.circular(4)),
              _pillFillPaint,
            );
            tp.paint(canvas, Offset(p.dx - tp.width * 0.5, p.dy - 14 - tp.height * 0.5));
          }
        }
      }
    }
  }

  void _drawCurrentMarker(
    Canvas canvas,
    Size size,
    double f,
    CelestialPosition pos,
    Color color,
    String name,
    bool isSun,
  ) {
    final p = _project(pos.azimuth, pos.altitude, size, f);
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
        canvas.drawCircle(
          p,
          16,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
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
        canvas.drawCircle(
          p,
          14,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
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

    canvas.drawCircle(
      p,
      22,
      Paint()
        ..color = Colors.white.withValues(alpha: isAbove ? 0.85 : 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final h = currentMinuteOfDay ~/ 60;
    final m = currentMinuteOfDay % 60;
    final timeStr = '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    final altStr = '${pos.altitude.round()}°';
    final horizonStatus = isAbove ? "" : " (Below Horizon)";
    final icon = isSun ? "☀️" : "🌙";
    final label = isSun
        ? "$icon Sun $timeStr • Alt $altStr$horizonStatus"
        : "$icon ${moonPhase.name} ${moonPhase.illuminationPercent}% • Alt $altStr$horizonStatus";

    final tp = _TextPainterCache.get(
      'body:$label',
      label,
      const TextStyle(
        color: Colors.white,
        fontSize: 10,
        fontWeight: FontWeight.bold,
        shadows: [Shadow(color: Colors.black, blurRadius: 4)],
      ),
    );

    final badgeW = tp.width + 14;
    final badgeCx = p.dx.clamp(badgeW * 0.5 + 8.0, math.max(badgeW * 0.5 + 8.0, size.width - badgeW * 0.5 - 8.0)).toDouble();
    final badgeCy = p.dy + (isAbove ? 34 : 24);
    final badgeRect = Rect.fromCenter(
      center: Offset(badgeCx, badgeCy),
      width: badgeW,
      height: 20,
    );
    final rrect = RRect.fromRectAndRadius(badgeRect, const Radius.circular(6));
    canvas.drawRRect(rrect, _badgeFillPaint);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: isAbove ? 0.7 : 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(canvas, Offset(badgeCx - tp.width * 0.5, badgeCy - tp.height * 0.5));
  }

  /// Directional pointer on screen border when celestial object is off-screen.
  /// Always points along camera-space direction (xc, -yc) regardless of zc sign
  /// so targets behind the viewer correctly point toward the shortest turn direction.
  void _drawOffscreenPointer(
    Canvas canvas,
    Size size,
    double f,
    CelestialPosition pos,
    Color color,
    String name,
    String icon,
  ) {
    final azR = pos.azimuth * math.pi / 180.0;
    final altR = pos.altitude * math.pi / 180.0;
    final xw = math.cos(altR) * math.sin(azR);
    final yw = math.cos(altR) * math.cos(azR);
    final zw = math.sin(altR);

    final xc = xw * _rx + yw * _ry + zw * _rz;
    final yc = xw * _ux + yw * _uy + zw * _uz;
    final zc = xw * _fx + yw * _fy + zw * _fz;

    if (zc > 0.05) {
      final px = (size.width * 0.5) + (xc / zc) * f;
      final py = (size.height * 0.5) - (yc / zc) * f;
      // Only show off-screen pointer once the celestial disc actually leaves the viewport
      if (px >= -16 && px <= size.width + 16 && py >= -16 && py <= size.height + 16) {
        return;
      }
    }

    // Camera-space direction toward target: +xc is right, -yc is down (screen Y)
    final double dx = xc;
    final double dy = -yc;
    final double angle = (dx.abs() < 1e-6 && dy.abs() < 1e-6) ? 0.0 : math.atan2(dy, dx);

    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final maxRx = math.max(10.0, cx - 52.0);
    final maxRy = math.max(10.0, cy - 68.0);

    final cosA = math.cos(angle);
    final sinA = math.sin(angle);
    final double scale;
    if (cosA.abs() * maxRy > sinA.abs() * maxRx) {
      scale = maxRx / math.max(1e-6, cosA.abs());
    } else {
      scale = maxRy / math.max(1e-6, sinA.abs());
    }

    final posX = cx + cosA * scale;
    final posY = cy + sinA * scale;

    final tp = _TextPainterCache.get(
      'off:$icon:$name',
      "$icon $name",
      const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
    );

    final chipW = tp.width + 20;
    const chipH = 24.0;
    final clampedX = posX.clamp(chipW * 0.5 + 14.0, math.max(chipW * 0.5 + 14.0, size.width - chipW * 0.5 - 14.0)).toDouble();
    final clampedY = posY.clamp(chipH * 0.5 + 18.0, math.max(chipH * 0.5 + 18.0, size.height - chipH * 0.5 - 18.0)).toDouble();

    // Directional chevron arrow outside chip border pointing toward the target
    final edgeDist = (cosA.abs() * chipH > sinA.abs() * chipW)
        ? (chipW * 0.5) / math.max(0.25, cosA.abs())
        : (chipH * 0.5) / math.max(0.25, sinA.abs());
    final tipX = clampedX + cosA * (edgeDist + 10.0);
    final tipY = clampedY + sinA * (edgeDist + 10.0);
    final baseX = clampedX + cosA * (edgeDist + 2.0);
    final baseY = clampedY + sinA * (edgeDist + 2.0);
    final perpX = -sinA * 5.0;
    final perpY = cosA * 5.0;
    final chevron = Path()
      ..moveTo(tipX, tipY)
      ..lineTo(baseX + perpX, baseY + perpY)
      ..lineTo(baseX - perpX, baseY - perpY)
      ..close();
    _offscreenArrowPaint.color = color.withValues(alpha: 0.92);
    canvas.drawPath(chevron, _offscreenArrowPaint);

    final chipRect = Rect.fromCenter(
      center: Offset(clampedX, clampedY),
      width: chipW,
      height: chipH,
    );
    final rrect = RRect.fromRectAndRadius(chipRect, const Radius.circular(12));
    canvas.drawRRect(rrect, _pillFillPaint);
    _offscreenBorderPaint.color = color.withValues(alpha: 0.85);
    canvas.drawRRect(rrect, _offscreenBorderPaint);
    tp.paint(canvas, Offset(clampedX - tp.width * 0.5, clampedY - tp.height * 0.5));
  }

  void _drawMeteorShowers(
    Canvas canvas,
    Size size,
    double f,
    List<MeteorShowerPosition> showers,
  ) {
    for (final shower in showers) {
      if (!shower.isCurrentlyActive) continue;
      final p = _project(shower.radiantAzimuth, shower.radiantAltitude, size, f);
      if (p == null) continue;

      canvas.drawCircle(
        p,
        16,
        shower.isPeakToday ? _meteorHaloPeakPaint : _meteorHaloNormalPaint,
      );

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
      canvas.drawPath(path, _meteorStarburstPaint);
      canvas.drawPath(path, _meteorStarStroke);

      for (int t = 0; t < 3; t++) {
        final angle = (t * 120.0 + 35.0) * math.pi / 180.0;
        canvas.drawLine(
          Offset(p.dx + math.cos(angle) * 14.0, p.dy + math.sin(angle) * 14.0),
          Offset(p.dx + math.cos(angle) * 30.0, p.dy + math.sin(angle) * 30.0),
          _meteorTrailPaint,
        );
      }

      final rateStr = shower.estimatedVisibleRate > 0
          ? "~${shower.estimatedVisibleRate.round()}/hr"
          : "Radiant low";
      final peakTag = shower.isPeakToday ? " ★ PEAK" : "";
      final label = "☄️ ${shower.info.name}$peakTag\n$rateStr • Alt: ${shower.radiantAltitude.round()}°";
      final tp = _TextPainterCache.get(
        'meteor:$label',
        label,
        const TextStyle(
          color: Color(0xFFFEF3C7),
          fontSize: 10,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Colors.black, blurRadius: 6)],
        ),
        textAlign: TextAlign.center,
      );
      tp.paint(canvas, Offset(p.dx - tp.width * 0.5, p.dy + 14));
    }
  }

  @override
  bool shouldRepaint(covariant AROverlayPainter oldDelegate) {
    if (poseNotifier != null) {
      return oldDelegate.fovH != fovH ||
          oldDelegate.fovLong != fovLong ||
          oldDelegate.previewSize != previewSize ||
          oldDelegate.zoom != zoom ||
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
        oldDelegate.fovLong != fovLong ||
        oldDelegate.previewSize != previewSize ||
        oldDelegate.zoom != zoom ||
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
