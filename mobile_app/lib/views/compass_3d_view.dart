import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/ephemeris_models.dart';
import '../services/sensor_service.dart';
import '../l10n/app_localizations.dart';

/// 3D Celestial Compass View.
/// Displays an interactive 3D celestial sphere containing an inner horizontal compass disc.
/// When the phone lies flat face up, it shows a flat 2D compass face with Sun and Moon lines.
/// When tilted, it smoothly transitions into a 3D celestial sphere that moves dynamically
/// with device heading, pitch, and roll sensors (or manual touch dragging).
class Compass3DView extends StatefulWidget {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final MilkyWayData? milkyWay;
  final List<ConstellationData>? constellations;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final VoidCallback? onOpenConstellations;

  const Compass3DView({
    super.key,
    required this.sunPosition,
    required this.moonPosition,
    required this.sunTrajectory,
    required this.moonTrajectory,
    this.milkyWay,
    this.constellations,
    this.showSun = true,
    this.showMoon = true,
    this.showMilkyWay = true,
    this.showConstellations = true,
    this.onOpenConstellations,
  });

  @override
  State<Compass3DView> createState() => _Compass3DViewState();
}

class _Compass3DViewState extends State<Compass3DView> with WidgetsBindingObserver {
  // Filtered values (smoothed via low-pass EMA filter)
  double _heading = 0.0;
  double _pitch = 0.0;
  double _roll = 0.0;

  bool _isDragging = false;
  bool _followSensors = true;

  VoidCallback? _sensorListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initSensors();
  }

  void _initSensors() {
    final sensorService = SensorService();
    sensorService.start();
    _heading = sensorService.heading.value;
    _pitch = sensorService.compass3dPitch.value;
    _roll = sensorService.compass3dRoll.value;
    sensorService.ensurePermissions();
    _sensorListener = () {
      if (_followSensors && !_isDragging && mounted) {
        setState(() {
          _heading = sensorService.heading.value;
          _pitch = sensorService.compass3dPitch.value;
          _roll = sensorService.compass3dRoll.value;
        });
      }
    };
    sensorService.heading.addListener(_sensorListener!);
    sensorService.compass3dPitch.addListener(_sensorListener!);
    sensorService.compass3dRoll.addListener(_sensorListener!);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _followSensors) {
      final sensorService = SensorService();
      _heading = sensorService.heading.value;
      _pitch = sensorService.compass3dPitch.value;
      _roll = sensorService.compass3dRoll.value;
      sensorService.ensurePermissions();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_sensorListener != null) {
      final sensorService = SensorService();
      sensorService.heading.removeListener(_sensorListener!);
      sensorService.compass3dPitch.removeListener(_sensorListener!);
      sensorService.compass3dRoll.removeListener(_sensorListener!);
      sensorService.stop();
    }
    super.dispose();
  }

  void _snapFlat() {
    setState(() {
      _followSensors = false;
      _pitch = 0.0;
      _roll = 0.0;
    });
  }

  void _toggleSensorFollow() {
    setState(() {
      _followSensors = !_followSensors;
      if (_followSensors) {
        final sensorService = SensorService();
        _heading = sensorService.heading.value;
        _pitch = sensorService.compass3dPitch.value;
        _roll = sensorService.compass3dRoll.value;
        sensorService.ensurePermissions();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isFlat = _pitch < 2.0;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Header title
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.explore, color: Color(0xFFFFB703), size: 20),
                const SizedBox(width: 8),
                const Text(
                  "3D Celestial Compass Sphere",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isFlat
                  ? "Flat Top-Down Compass Face (Phone Flat Face Up)"
                  : "3D Celestial Sphere (Tilt: ${_pitch.toStringAsFixed(0)}° • Heading: ${_heading.toStringAsFixed(0)}°)",
              style: TextStyle(
                color: isFlat ? const Color(0xFF38BDF8) : Colors.white60,
                fontSize: 12,
                fontWeight: isFlat ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 12),

            // Compass Accuracy Warning Chip
            ValueListenableBuilder<CompassAccuracy>(
              valueListenable: SensorService().compassAccuracy,
              builder: (context, acc, _) {
                if (acc == CompassAccuracy.high) return const SizedBox.shrink();
                final isUnreliable = acc == CompassAccuracy.unreliable;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GestureDetector(
                    onTap: () => _showCalibrationModal(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isUnreliable
                            ? const Color(0xE6EF4444)
                            : const Color(0xE6F59E0B),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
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
                            l10n?.uncalibratedWave ??
                                (isUnreliable
                                    ? "Compass Uncalibrated • Tap to Wave ∞"
                                    : "Low Compass Accuracy • Tap to Wave ∞"),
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
            ),

            // Mode controls (Sensor Follow, Snap Flat, Trim & Constellations)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildActionButton(
                  icon: _followSensors ? Icons.sensors : Icons.sensors_off,
                  label: _followSensors ? "Live Sensors" : "Manual Drag",
                  active: _followSensors,
                  onTap: _toggleSensorFollow,
                ),
                _buildActionButton(
                  icon: Icons.stay_current_portrait_outlined,
                  label: "Snap Flat",
                  active: isFlat,
                  onTap: _snapFlat,
                ),
                ValueListenableBuilder<double>(
                  valueListenable: SensorService().calibrationOffset,
                  builder: (context, offset, _) {
                    final hasOffset = offset.abs() > 0.05;
                    return _buildActionButton(
                      icon: Icons.tune,
                      label: hasOffset
                          ? "Trim: ${offset > 0 ? "+" : ""}${offset.toStringAsFixed(0)}°"
                          : "Trim",
                      active: hasOffset,
                      onTap: () => _showTrimSheet(context),
                    );
                  },
                ),
                if (widget.onOpenConstellations != null)
                  _buildActionButton(
                    icon: Icons.auto_awesome,
                    label: widget.showConstellations
                        ? "✨ Stars (${widget.constellations?.length ?? 0})"
                        : "✨ Stars Off",
                    active: widget.showConstellations,
                    onTap: widget.onOpenConstellations!,
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // 3D Spherical Compass Canvas with Pan Drag
            GestureDetector(
              onPanStart: (_) {
                setState(() {
                  _isDragging = true;
                  _followSensors = false;
                });
              },
              onPanUpdate: (details) {
                setState(() {
                  _heading = (_heading - details.delta.dx * 0.4 + 360.0) % 360.0;
                  _pitch = (_pitch + details.delta.dy * 0.4).clamp(0.0, 90.0);
                });
              },
              onPanEnd: (_) {
                setState(() {
                  _isDragging = false;
                });
              },
              child: SizedBox(
                width: 320,
                height: 320,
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
                  pitch: _pitch,
                  roll: _roll,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Informational Data Cards (Sun, Moon & Milky Way Core readouts)
            Row(
              children: [
                if (widget.showSun)
                  Expanded(
                    child: _buildPosCard(
                      title: "☀️ Sun",
                      azimuth: widget.sunPosition.azimuth,
                      altitude: widget.sunPosition.altitude,
                      isAbove: widget.sunPosition.isAboveHorizon,
                      accentColor: const Color(0xFFFFB703),
                    ),
                  ),
                if (widget.showSun && (widget.showMoon || (widget.showMilkyWay && widget.milkyWay != null)))
                  const SizedBox(width: 8),
                if (widget.showMoon)
                  Expanded(
                    child: _buildPosCard(
                      title: "🌙 Moon",
                      azimuth: widget.moonPosition.azimuth,
                      altitude: widget.moonPosition.altitude,
                      isAbove: widget.moonPosition.isAboveHorizon,
                      accentColor: const Color(0xFF38BDF8),
                    ),
                  ),
                if (widget.showMilkyWay && widget.milkyWay != null) ...[
                  if (widget.showMoon) const SizedBox(width: 8),
                  Expanded(
                    child: _buildPosCard(
                      title: "🌌 MW Core",
                      azimuth: widget.milkyWay!.corePosition.azimuth,
                      altitude: widget.milkyWay!.corePosition.altitude,
                      isAbove: widget.milkyWay!.isCoreAboveHorizon,
                      accentColor: const Color(0xFFA855F7),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),

            // Legend
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                _buildLegend(const Color(0xFFFFB703), "Sun Arc & Line", widget.showSun),
                _buildLegend(const Color(0xFF38BDF8), "Moon Arc & Line", widget.showMoon),
                _buildLegend(const Color(0xFFA855F7), "Milky Way", widget.showMilkyWay),
                _buildLegend(const Color(0xFF7DD3FC), "Constellations", widget.showConstellations),
                _buildLegend(const Color(0xFFF43F5E), "North (0°)", true),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active ? const Color(0xFFFFB703) : Colors.white24,
            width: active ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? const Color(0xFFFFB703) : Colors.white60),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white60,
                fontSize: 12,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPosCard({
    required String title,
    required double azimuth,
    required double altitude,
    required bool isAbove,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(color: accentColor, fontWeight: FontWeight.bold, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isAbove ? const Color(0xFF4ADE80) : Colors.white24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              Text(
                "Alt: ${altitude >= 0 ? "+" : ""}${altitude.toStringAsFixed(0)}°",
                style: const TextStyle(color: Colors.white, fontSize: 10),
              ),
              Text(
                "Az: ${azimuth.toStringAsFixed(0)}°",
                style: const TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegend(Color color, String label, bool active) {
    return Opacity(
      opacity: active ? 1.0 : 0.35,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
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

  void _showTrimSheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sensor = SensorService();
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tune, color: Color(0xFF38BDF8), size: 22),
                      const SizedBox(width: 10),
                      Text(
                        l10n?.compassHeadingTrim ?? "Compass Heading Trim",
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white60),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<double>(
                    valueListenable: sensor.calibrationOffset,
                    builder: (context, offset, _) {
                      final offsetStr = "${offset > 0 ? "+" : ""}${offset.toStringAsFixed(1)}";
                      return Text(
                        l10n != null ? l10n.currentOffset(offsetStr) : "Current Offset: $offsetStr°",
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 16, fontWeight: FontWeight.bold),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  // Align to Sun button
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFFB703),
                        side: const BorderSide(color: Color(0xFFFFB703)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.wb_sunny, size: 18),
                      label: Text(
                        l10n != null
                            ? l10n.alignToSunAngle(widget.sunPosition.azimuth.toStringAsFixed(0))
                            : "Align Current Heading to Sun (${widget.sunPosition.azimuth.toStringAsFixed(0)}°)",
                      ),
                      onPressed: () {
                        sensor.alignToKnownAzimuth(widget.sunPosition.azimuth);
                        setModalState(() {});
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Nudge Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildNudgeBtn("-5°", () { sensor.nudgeCalibration(-5.0); setModalState(() {}); }),
                      _buildNudgeBtn("-1°", () { sensor.nudgeCalibration(-1.0); setModalState(() {}); }),
                      _buildNudgeBtn("+1°", () { sensor.nudgeCalibration(1.0); setModalState(() {}); }),
                      _buildNudgeBtn("+5°", () { sensor.nudgeCalibration(5.0); setModalState(() {}); }),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF334155),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        onPressed: () { sensor.resetCalibration(); setModalState(() {}); },
                        child: Text(l10n?.resetBtn ?? "Reset", style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNudgeBtn(String label, VoidCallback onTap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1E293B),
        side: const BorderSide(color: Colors.white24),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      onPressed: onTap,
      child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    );
  }
}

/// Reusable 3D Celestial Compass Sphere Widget.
/// Can be embedded inside the main 3D Compass tab and inside AR mode.
class Compass3DSphere extends StatelessWidget {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final MilkyWayData? milkyWay;
  final List<ConstellationData>? constellations;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final double heading; // 0 = North, 90 = East, etc.
  final double pitch;   // 0 = flat face up (top-down), 90 = side profile
  final double roll;
  final bool isMini;    // For compact HUD display in AR mode

  const Compass3DSphere({
    super.key,
    required this.sunPosition,
    required this.moonPosition,
    required this.sunTrajectory,
    required this.moonTrajectory,
    this.milkyWay,
    this.constellations,
    this.showSun = true,
    this.showMoon = true,
    this.showMilkyWay = true,
    this.showConstellations = true,
    this.heading = 0.0,
    this.pitch = 0.0,
    this.roll = 0.0,
    this.isMini = false,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: Compass3DPainter(
        sunPosition: sunPosition,
        moonPosition: moonPosition,
        sunTrajectory: sunTrajectory,
        moonTrajectory: moonTrajectory,
        milkyWay: milkyWay,
        constellations: constellations,
        showSun: showSun,
        showMoon: showMoon,
        showMilkyWay: showMilkyWay,
        showConstellations: showConstellations,
        heading: heading,
        pitch: pitch,
        roll: roll,
        isMini: isMini,
      ),
    );
  }
}

/// 3D Spherical Compass Custom Painter.
/// Projects 3D points on and inside the sphere onto 2D screen coordinates.
class Compass3DPainter extends CustomPainter {
  final CelestialPosition sunPosition;
  final CelestialPosition moonPosition;
  final List<TrajectoryPointData> sunTrajectory;
  final List<TrajectoryPointData> moonTrajectory;
  final MilkyWayData? milkyWay;
  final List<ConstellationData>? constellations;
  final bool showSun;
  final bool showMoon;
  final bool showMilkyWay;
  final bool showConstellations;
  final double heading;
  final double pitch;
  final double roll;
  final bool isMini;

  Compass3DPainter({
    required this.sunPosition,
    required this.moonPosition,
    required this.sunTrajectory,
    required this.moonTrajectory,
    this.milkyWay,
    this.constellations,
    required this.showSun,
    required this.showMoon,
    this.showMilkyWay = true,
    this.showConstellations = true,
    required this.heading,
    required this.pitch,
    required this.roll,
    this.isMini = false,
  });

  /// Converts spherical horizontal coordinates (Azimuth, Altitude) to 3D world vector (East, North, Up)
  /// X = cos(alt) * sin(az) [East]
  /// Y = cos(alt) * cos(az) [North]
  /// Z = sin(alt)           [Zenith]
  ///
  /// Then transforms into screen space using heading, pitch, and roll:
  /// - When pitch = 0 (phone flat face up): Top-down orthographic view of horizontal compass face.
  /// - When pitch > 0: Smoothly tilts into 3D perspective sphere.
  _Point3D _projectToScreen(
    double az,
    double alt,
    Offset center,
    double radius,
  ) {
    final azR = az * math.pi / 180.0;
    final altR = alt * math.pi / 180.0;

    final x0 = math.cos(altR) * math.sin(azR);
    final y0 = math.cos(altR) * math.cos(azR);
    final z0 = math.sin(altR);

    return _transformVec(x0, y0, z0, center, radius);
  }

  _Point3D _transformVec(
    double x0,
    double y0,
    double z0,
    Offset center,
    double radius,
  ) {
    // 1. Azimuth heading rotation around Z-axis (North aligns with heading)
    final hR = heading * math.pi / 180.0;
    final cosH = math.cos(hR);
    final sinH = math.sin(hR);
    final x1 = x0 * cosH - y0 * sinH;
    final y1 = x0 * sinH + y0 * cosH;
    final z1 = z0;

    // 2. Pitch tilt around X-axis:
    // When pitch = 0 (flat): camera looks from Zenith (+Z) down to origin (top-down view)
    // As pitch increases toward 90°: camera tilts down to look from the side
    final pR = pitch * math.pi / 180.0;
    final cosP = math.cos(pR);
    final sinP = math.sin(pR);

    final x2 = x1;
    final y2 = y1 * cosP + z1 * sinP;
    final z2 = -y1 * sinP + z1 * cosP;

    // 3. Roll rotation around line of sight
    final rR = roll * math.pi / 180.0;
    final cosR = math.cos(rR);
    final sinR = math.sin(rR);

    final x3 = x2 * cosR - y2 * sinR;
    final y3 = x2 * sinR + y2 * cosR;
    final z3 = z2;

    // In top-down view (pitch = 0):
    // Screen X = +x3 (East is right when heading=0)
    // Screen Y = -y3 (North is up when heading=0)
    // Depth = z3 (Zenith is closest, Nadir is deepest)
    // Weak perspective factor d / (d - z3 * factor)
    final pFactor = 1.0 / (1.0 + (1.0 - z3) * 0.15 * (pitch / 90.0));
    final sx = center.dx + x3 * radius * pFactor;
    final sy = center.dy - y3 * radius * pFactor;

    return _Point3D(sx, sy, z3);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * (isMini ? 0.44 : 0.42);

    // 1. Outer Sphere Background & Subtle Glassmorphic Shading
    final spherePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF0F172A).withValues(alpha: 0.95),
          const Color(0xFF060913),
        ],
        stops: const [0.6, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, spherePaint);

    // Sphere outer border rim
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: isMini ? 0.4 : 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isMini ? 1.5 : 2.0,
    );

    // 2. 3D Celestial Grid (Altitude Parallels & Meridians when tilted)
    if (pitch > 4.0) {
      _drawCelestialGrid(canvas, center, radius);
    }

    // 3. Horizontal Compass Disc at Altitude = 0°
    _drawHorizontalCompassDisc(canvas, center, radius);

    // 4. Sun Trajectory Line & Footprint Drop Lines
    if (showSun && sunTrajectory.isNotEmpty) {
      _drawTrajectoryLine(
        canvas: canvas,
        trajectory: sunTrajectory,
        center: center,
        radius: radius,
        color: const Color(0xFFFFB703),
      );
    }

    // 5. Moon Trajectory Line
    if (showMoon && moonTrajectory.isNotEmpty) {
      _drawTrajectoryLine(
        canvas: canvas,
        trajectory: moonTrajectory,
        center: center,
        radius: radius,
        color: const Color(0xFF38BDF8),
      );
    }

    // 6. Current Sun Position, Ray from Center, and Drop Line
    if (showSun) {
      _drawCelestialBody(
        canvas: canvas,
        pos: sunPosition,
        center: center,
        radius: radius,
        color: const Color(0xFFFFB703),
        label: "Sun",
        isSun: true,
      );
    }

    // 7. Current Moon Position, Ray from Center, and Drop Line
    if (showMoon) {
      _drawCelestialBody(
        canvas: canvas,
        pos: moonPosition,
        center: center,
        radius: radius,
        color: const Color(0xFF38BDF8),
        label: "Moon",
        isSun: false,
      );
    }

    // 8. Milky Way Arch and Galactic Core
    if (showMilkyWay && milkyWay != null) {
      _drawMilkyWay(
        canvas: canvas,
        center: center,
        radius: radius,
        milkyWay: milkyWay!,
      );
    }

    // 9. Constellations (Asterism lines, star nodes, and labels)
    if (showConstellations && constellations != null && constellations!.isNotEmpty) {
      _drawConstellations(
        canvas: canvas,
        center: center,
        radius: radius,
        constellations: constellations!,
      );
    }

    // 10. Sphere Center Pivot Marker
    canvas.drawCircle(
      center,
      isMini ? 2.5 : 3.5,
      Paint()..color = Colors.white70,
    );
  }

  void _drawConstellations({
    required Canvas canvas,
    required Offset center,
    required double radius,
    required List<ConstellationData> constellations,
  }) {
    final linePaint = Paint()
      ..color = const Color(0x997DD3FC)
      ..strokeWidth = isMini ? 0.8 : 1.2
      ..style = PaintingStyle.stroke;

    final starPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final starGlowPaint = Paint()
      ..color = const Color(0x6638BDF8)
      ..style = PaintingStyle.fill;

    for (final c in constellations) {
      final projectedStars = <_Point3D>[];
      for (final star in c.stars) {
        projectedStars.add(_projectToScreen(star.azimuth, star.altitude, center, radius));
      }

      // Draw stick figure lines
      for (final line in c.lines) {
        if (line.length >= 2) {
          final iA = line[0];
          final iB = line[1];
          if (iA < projectedStars.length && iB < projectedStars.length) {
            final pA = projectedStars[iA];
            final pB = projectedStars[iB];
            if (!pA.isBehind || !pB.isBehind || pitch < 10.0) {
              canvas.drawLine(Offset(pA.x, pA.y), Offset(pB.x, pB.y), linePaint);
            }
          }
        }
      }

      // Draw star nodes
      for (int i = 0; i < c.stars.length; i++) {
        final star = c.stars[i];
        final p = projectedStars[i];
        if (p.isBehind && pitch > 15.0) continue;

        final nodeRadius = isMini
            ? 1.2
            : (star.magnitude < 1.0 ? 3.0 : (star.magnitude < 2.5 ? 2.2 : 1.6));

        if (!isMini && star.magnitude < 2.0) {
          canvas.drawCircle(Offset(p.x, p.y), nodeRadius + 2.5, starGlowPaint);
        }
        canvas.drawCircle(Offset(p.x, p.y), nodeRadius, starPaint);
      }

      // Draw constellation label if not mini
      if (!isMini && (c.isAnyStarAboveHorizon || pitch < 10.0)) {
        final centerP = _projectToScreen(c.centerAzimuth, c.centerAltitude, center, radius);
        if (!centerP.isBehind || pitch < 15.0) {
          final tp = TextPainter(
            text: TextSpan(
              text: "✨ ${c.name}",
              style: const TextStyle(
                color: Color(0xFFBAE6FD),
                fontSize: 10,
                fontWeight: FontWeight.w600,
                shadows: [
                  Shadow(color: Colors.black, blurRadius: 4),
                ],
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();

          final pillRect = Rect.fromCenter(
            center: Offset(centerP.x, centerP.y - 12),
            width: tp.width + 8,
            height: tp.height + 4,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(pillRect, const Radius.circular(4)),
            Paint()..color = const Color(0xCC0F172A),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(pillRect, const Radius.circular(4)),
            Paint()
              ..color = const Color(0x6638BDF8)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.5,
          );
          tp.paint(canvas, Offset(pillRect.left + 4, pillRect.top + 2));
        }
      }
    }
  }

  void _drawMilkyWay({
    required Canvas canvas,
    required Offset center,
    required double radius,
    required MilkyWayData milkyWay,
  }) {
    // 1. Galactic Plane Arch (Stellar nebula ribbon)
    if (milkyWay.planePoints.isNotEmpty) {
      final abovePath = Path();
      final belowPath = Path();
      bool startedAbove = false;
      bool startedBelow = false;

      for (final pt in milkyWay.planePoints) {
        final screenPt = _projectToScreen(pt.azimuth, pt.altitude, center, radius);
        if (pt.isAboveHorizon) {
          if (!startedAbove) {
            abovePath.moveTo(screenPt.x, screenPt.y);
            startedAbove = true;
          } else {
            abovePath.lineTo(screenPt.x, screenPt.y);
          }
          startedBelow = false;
        } else {
          if (!startedBelow) {
            belowPath.moveTo(screenPt.x, screenPt.y);
            startedBelow = true;
          } else {
            belowPath.lineTo(screenPt.x, screenPt.y);
          }
          startedAbove = false;
        }
      }

      // Outer nebula glow
      canvas.drawPath(
        abovePath,
        Paint()
          ..color = const Color(0xFFA855F7).withValues(alpha: isMini ? 0.25 : 0.4)
          ..strokeWidth = isMini ? 3.0 : 5.0
          ..style = PaintingStyle.stroke,
      );

      // Core nebula spine
      canvas.drawPath(
        abovePath,
        Paint()
          ..color = const Color(0xFFC084FC).withValues(alpha: isMini ? 0.6 : 0.8)
          ..strokeWidth = isMini ? 1.5 : 2.0
          ..style = PaintingStyle.stroke,
      );

      // Below horizon subtle trace
      canvas.drawPath(
        belowPath,
        Paint()
          ..color = const Color(0xFFA855F7).withValues(alpha: 0.15)
          ..strokeWidth = isMini ? 1.0 : 1.2
          ..style = PaintingStyle.stroke,
      );
    }

    // 2. Galactic Center (Sagittarius A*) Core
    final core = milkyWay.corePosition;
    final corePt = _projectToScreen(core.azimuth, core.altitude, center, radius);
    final footPt = _projectToScreen(core.azimuth, 0.0, center, radius);
    const coreColor = Color(0xFFC084FC);

    // Ray line from center to core
    canvas.drawLine(
      center,
      Offset(corePt.x, corePt.y),
      Paint()
        ..color = coreColor.withValues(alpha: core.isAboveHorizon ? 0.6 : 0.25)
        ..strokeWidth = isMini ? 1.0 : 1.5,
    );

    // Drop line from core to horizontal compass plane
    if (core.altitude.abs() > 1.0) {
      canvas.drawLine(
        Offset(corePt.x, corePt.y),
        Offset(footPt.x, footPt.y),
        Paint()
          ..color = coreColor.withValues(alpha: 0.3)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke,
      );

      // Footprint marker on the compass disc
      canvas.drawCircle(
        Offset(footPt.x, footPt.y),
        isMini ? 2.0 : 2.5,
        Paint()..color = coreColor.withValues(alpha: 0.6),
      );
    }

    // Radiant core aura & star cluster nucleus without GPU blur
    final coreRadius = isMini ? 3.5 : 6.0;
    canvas.drawCircle(
      Offset(corePt.x, corePt.y),
      coreRadius * 2.2,
      Paint()
        ..color = const Color(0xFFA855F7).withValues(alpha: core.isAboveHorizon ? 0.35 : 0.12)
        ..style = PaintingStyle.fill,
    );

    canvas.drawCircle(
      Offset(corePt.x, corePt.y),
      coreRadius,
      Paint()..color = core.isAboveHorizon ? const Color(0xFFE9D5FF) : const Color(0xFF9333EA),
    );

    canvas.drawCircle(
      Offset(corePt.x, corePt.y),
      coreRadius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    if (!isMini) {
      final labelText = "🌌 MW Core (${core.altitude >= 0 ? "+" : ""}${core.altitude.toStringAsFixed(0)}°)";
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: const TextStyle(
            color: Color(0xFFE9D5FF),
            fontWeight: FontWeight.bold,
            fontSize: 10,
            shadows: [Shadow(color: Colors.black, blurRadius: 4)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(canvas, Offset(corePt.x + coreRadius + 4, corePt.y - tp.height / 2));
    }
  }

  void _drawCelestialGrid(Canvas canvas, Offset center, double radius) {
    // Altitude parallels: +30°, +60° above horizon and -30° below horizon
    for (final alt in [60.0, 30.0, -30.0]) {
      final path = Path();
      bool first = true;
      for (double az = 0; az <= 360; az += 10) {
        final pt = _projectToScreen(az, alt, center, radius);
        if (first) {
          path.moveTo(pt.x, pt.y);
          first = false;
        } else {
          path.lineTo(pt.x, pt.y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withValues(alpha: alt > 0 ? 0.08 : 0.04)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // Polar Axis: Zenith (Alt +90°) to Nadir (Alt -90°)
    final zenithPt = _projectToScreen(0, 90, center, radius);
    final nadirPt = _projectToScreen(0, -90, center, radius);
    canvas.drawLine(
      Offset(zenithPt.x, zenithPt.y),
      Offset(nadirPt.x, nadirPt.y),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..strokeWidth = 1.0,
    );
  }

  void _drawHorizontalCompassDisc(Canvas canvas, Offset center, double radius) {
    // The horizon disc is the circle at alt = 0°
    final horizonPath = Path();
    bool first = true;
    for (double az = 0; az <= 360; az += 5) {
      final pt = _projectToScreen(az, 0.0, center, radius);
      if (first) {
        horizonPath.moveTo(pt.x, pt.y);
        first = false;
      } else {
        horizonPath.lineTo(pt.x, pt.y);
      }
    }

    // Disc fill
    canvas.drawPath(
      horizonPath,
      Paint()
        ..color = const Color(0xFF1E293B).withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );

    // Horizon boundary rim
    canvas.drawPath(
      horizonPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isMini ? 1.0 : 1.5,
    );

    // Degree tick marks on the horizon ring (every 30 degrees)
    for (double az = 0; az < 360; az += 30) {
      final inner = _projectToScreen(az, 0.0, center, radius * 0.94);
      final outer = _projectToScreen(az, 0.0, center, radius);
      canvas.drawLine(
        Offset(inner.x, inner.y),
        Offset(outer.x, outer.y),
        Paint()
          ..color = Colors.white38
          ..strokeWidth = 1.0,
      );
    }

    // Cardinal Points (N, E, S, W) and Intercardinals
    final cardinals = [
      {'l': 'N', 'az': 0.0, 'c': const Color(0xFFF43F5E), 'major': true},
      {'l': 'E', 'az': 90.0, 'c': const Color(0xFF38BDF8), 'major': true},
      {'l': 'S', 'az': 180.0, 'c': const Color(0xFFFFB703), 'major': true},
      {'l': 'W', 'az': 270.0, 'c': const Color(0xFF38BDF8), 'major': true},
      if (!isMini) ...[
        {'l': 'NE', 'az': 45.0, 'c': Colors.white54, 'major': false},
        {'l': 'SE', 'az': 135.0, 'c': Colors.white54, 'major': false},
        {'l': 'SW', 'az': 225.0, 'c': Colors.white54, 'major': false},
        {'l': 'NW', 'az': 315.0, 'c': Colors.white54, 'major': false},
      ],
    ];

    for (final cd in cardinals) {
      final az = cd['az'] as double;
      final label = cd['l'] as String;
      final color = cd['c'] as Color;
      final isMajor = cd['major'] as bool;

      // Position slightly inside or right on the rim
      final p = _projectToScreen(az, 0.0, center, radius * (isMajor ? 0.85 : 0.88));

      // Draw North indicator needle/arrow
      if (label == 'N') {
        final arrowTip = _projectToScreen(0.0, 0.0, center, radius * 0.98);
        final arrowBaseL = _projectToScreen(350.0, 0.0, center, radius * 0.72);
        final arrowBaseR = _projectToScreen(10.0, 0.0, center, radius * 0.72);

        final arrowPath = Path()
          ..moveTo(arrowTip.x, arrowTip.y)
          ..lineTo(arrowBaseL.x, arrowBaseL.y)
          ..lineTo(center.dx, center.dy)
          ..lineTo(arrowBaseR.x, arrowBaseR.y)
          ..close();

        canvas.drawPath(
          arrowPath,
          Paint()..color = const Color(0xFFF43F5E).withValues(alpha: 0.65),
        );
      }

      final fontSize = isMini ? (isMajor ? 9.0 : 7.0) : (isMajor ? 13.0 : 9.0);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            fontWeight: isMajor ? FontWeight.bold : FontWeight.w500,
            fontSize: fontSize,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(canvas, Offset(p.x - tp.width / 2, p.y - tp.height / 2));
    }
  }

  void _drawTrajectoryLine({
    required Canvas canvas,
    required List<TrajectoryPointData> trajectory,
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final abovePath = Path();
    final belowPath = Path();
    bool startedAbove = false;
    bool startedBelow = false;

    for (final pt in trajectory) {
      final screenPt = _projectToScreen(pt.azimuth, pt.altitude, center, radius);

      if (pt.isAboveHorizon) {
        if (!startedAbove) {
          abovePath.moveTo(screenPt.x, screenPt.y);
          startedAbove = true;
        } else {
          abovePath.lineTo(screenPt.x, screenPt.y);
        }
        startedBelow = false;
      } else {
        if (!startedBelow) {
          belowPath.moveTo(screenPt.x, screenPt.y);
          startedBelow = true;
        } else {
          belowPath.lineTo(screenPt.x, screenPt.y);
        }
        startedAbove = false;
      }
    }

    // Render above horizon path (bright, thick)
    canvas.drawPath(
      abovePath,
      Paint()
        ..color = color
        ..strokeWidth = isMini ? 1.5 : 2.5
        ..style = PaintingStyle.stroke,
    );

    // Render below horizon path (subtle, translucent)
    canvas.drawPath(
      belowPath,
      Paint()
        ..color = color.withValues(alpha: 0.25)
        ..strokeWidth = isMini ? 1.0 : 1.2
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawCelestialBody({
    required Canvas canvas,
    required CelestialPosition pos,
    required Offset center,
    required double radius,
    required Color color,
    required String label,
    required bool isSun,
  }) {
    // 3D position of celestial body on sphere
    final bodyPt = _projectToScreen(pos.azimuth, pos.altitude, center, radius);

    // Footprint on horizontal compass plate (altitude = 0°)
    final footPt = _projectToScreen(pos.azimuth, 0.0, center, radius);

    // 1. Sun/Moon Ray Line: from center of sphere to celestial position
    canvas.drawLine(
      center,
      Offset(bodyPt.x, bodyPt.y),
      Paint()
        ..color = color.withValues(alpha: pos.isAboveHorizon ? 0.75 : 0.35)
        ..strokeWidth = isMini ? 1.0 : 1.8,
    );

    // 2. Drop Line: perpendicular from body down to horizontal compass footprint
    if (pos.altitude.abs() > 1.0) {
      canvas.drawLine(
        Offset(bodyPt.x, bodyPt.y),
        Offset(footPt.x, footPt.y),
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..strokeWidth = 1.0
          ..style = PaintingStyle.stroke,
      );

      // Footprint marker on the compass disc
      canvas.drawCircle(
        Offset(footPt.x, footPt.y),
        isMini ? 2.0 : 3.0,
        Paint()..color = color.withValues(alpha: 0.5),
      );
    }

    // 3. Radiant Glow & Celestial Body Sphere
    final bodyRadius = isMini ? (isSun ? 4.5 : 3.5) : (isSun ? 8.0 : 6.5);

    // Outer aura without GPU blur
    canvas.drawCircle(
      Offset(bodyPt.x, bodyPt.y),
      bodyRadius * 1.8,
      Paint()
        ..color = color.withValues(alpha: pos.isAboveHorizon ? 0.25 : 0.08)
        ..style = PaintingStyle.fill,
    );

    // Core body
    canvas.drawCircle(
      Offset(bodyPt.x, bodyPt.y),
      bodyRadius,
      Paint()..color = pos.isAboveHorizon ? color : color.withValues(alpha: 0.4),
    );
    canvas.drawCircle(
      Offset(bodyPt.x, bodyPt.y),
      bodyRadius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // 4. Label text (non-mini mode)
    if (!isMini) {
      final labelText = "$label (${pos.altitude >= 0 ? "+" : ""}${pos.altitude.toStringAsFixed(0)}°)";
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 10,
            shadows: const [
              Shadow(color: Colors.black, blurRadius: 4),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(
        canvas,
        Offset(bodyPt.x + bodyRadius + 4, bodyPt.y - tp.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant Compass3DPainter oldDelegate) => true;
}

class _Point3D {
  final double x;
  final double y;
  final double z;
  const _Point3D(this.x, this.y, this.z);

  bool get isBehind => z < -0.15;
}

