import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vector_math/vector_math_64.dart';

/// Represents a 3-axis smoothed orientation in degrees.
class SmoothedOrientation {
  final double heading; // 0.0 to 360.0
  final double pitch; // -85.0 to +85.0 (AR elevation)
  final double roll; // -90.0 to +90.0 (AR roll)
  final double compass3dPitch; // 0.0 to 90.0 (Compass 3D view pitch)
  final double compass3dRoll; // -60.0 to +60.0 (Compass 3D view roll)

  const SmoothedOrientation({
    required this.heading,
    required this.pitch,
    required this.roll,
    this.compass3dPitch = 0.0,
    this.compass3dRoll = 0.0,
  });

  @override
  String toString() =>
      'SmoothedOrientation(heading: ${heading.toStringAsFixed(1)}°, pitch: ${pitch.toStringAsFixed(1)}°, roll: ${roll.toStringAsFixed(1)}°)';
}

/// Multi-stage adaptive sensor smoothing filter to eliminate hand-shake jitter
/// while maintaining responsive tracking during intentional sweeping.
///
/// Implements 3 stages:
/// 1. Jitter Gate (adaptive deadband + spike rejection)
/// 2. Adaptive EMA (dynamic alpha based on angular velocity)
/// 3. Velocity Damping (overshoot prevention on direction changes)
class SensorSmoother {
  final double deadbandMin; // e.g. 0.08° during fast motion
  final double deadbandMax; // e.g. 0.30° when stationary
  final double spikeRejectThreshold; // e.g. 30.0° / frame
  final double alphaMin; // e.g. 0.06 (heavy smoothing, ~0.5 Hz)
  final double alphaMax; // e.g. 0.25 (fast tracking, ~2.0 Hz)
  final double velocityLow; // e.g. 2.0 °/s
  final double velocityHigh; // e.g. 15.0 °/s
  final double overshootDamp; // e.g. 0.5
  final int spikeConfirmCount; // consecutive frames before re-acquiring spike (default 3)

  double _smoothedHeading = 0.0;
  double _smoothedPitch = 0.0;
  double _smoothedRoll = 0.0;
  double _smoothedCompass3dPitch = 0.0;
  double _smoothedCompass3dRoll = 0.0;

  double _prevRawHeading = 0.0;
  double _prevRawPitch = 0.0;
  double _prevRawRoll = 0.0;

  int _spikeCountH = 0;
  double _candidateSpikeH = 0.0;
  int _spikeCountP = 0;
  double _candidateSpikeP = 0.0;
  int _spikeCountR = 0;
  double _candidateSpikeR = 0.0;

  double _prevVelocityH = 0.0;
  double _prevVelocityP = 0.0;
  double _prevVelocityR = 0.0;

  double _recentSpeedH = 0.0;
  double _recentSpeedP = 0.0;
  double _recentSpeedR = 0.0;

  bool _initialized = false;

  SensorSmoother({
    this.deadbandMin = 0.12,
    this.deadbandMax = 0.35,
    this.spikeRejectThreshold = 30.0,
    this.alphaMin = 0.05,
    this.alphaMax = 0.25,
    this.velocityLow = 3.0,
    this.velocityHigh = 20.0,
    this.overshootDamp = 0.5,
    this.spikeConfirmCount = 3,
  });

  bool get isInitialized => _initialized;
  double get smoothedHeading => _smoothedHeading;
  double get smoothedPitch => _smoothedPitch;
  double get smoothedRoll => _smoothedRoll;
  double get recentSpeedH => _recentSpeedH;
  double get recentSpeedP => _recentSpeedP;
  double get recentSpeedR => _recentSpeedR;

  /// Shortest angular difference from current to target in degrees [-180, 180].
  static double shortestAngleDiff(double target, double current) {
    double diff = (target - current) % 360.0;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  void reset() {
    _smoothedHeading = 0.0;
    _smoothedPitch = 0.0;
    _smoothedRoll = 0.0;
    _smoothedCompass3dPitch = 0.0;
    _smoothedCompass3dRoll = 0.0;
    _prevRawHeading = 0.0;
    _prevRawPitch = 0.0;
    _prevRawRoll = 0.0;
    _prevVelocityH = 0.0;
    _prevVelocityP = 0.0;
    _prevVelocityR = 0.0;
    _recentSpeedH = 0.0;
    _recentSpeedP = 0.0;
    _recentSpeedR = 0.0;
    _spikeCountH = 0;
    _spikeCountP = 0;
    _spikeCountR = 0;
    _candidateSpikeH = 0.0;
    _candidateSpikeP = 0.0;
    _candidateSpikeR = 0.0;
    _initialized = false;
  }

  /// Re-seeds heading when coordinate system flips (e.g. upside-down mount inversion)
  /// so it does not trigger false spike rejections.
  void reseedHeading(double deltaDeg) {
    if (!_initialized) return;
    _smoothedHeading = (_smoothedHeading + deltaDeg + 360.0) % 360.0;
    _prevRawHeading = (_prevRawHeading + deltaDeg + 360.0) % 360.0;
    _candidateSpikeH = (_candidateSpikeH + deltaDeg + 360.0) % 360.0;
    _spikeCountH = 0;
    _prevVelocityH = 0.0;
  }

  /// Process raw inputs and return smoothed orientation.
  SmoothedOrientation update({
    required double rawHeading,
    required double rawPitch,
    required double rawRoll,
    double rawCompass3dPitch = 0.0,
    double rawCompass3dRoll = 0.0,
    double dt = 0.02, // 20ms = 50 FPS default
  }) {
    if (dt <= 0) dt = 0.02;

    if (!_initialized) {
      _smoothedHeading = (rawHeading + 360.0) % 360.0;
      _smoothedPitch = rawPitch.clamp(-85.0, 85.0);
      _smoothedRoll = rawRoll.clamp(-90.0, 90.0);
      _smoothedCompass3dPitch = rawCompass3dPitch.clamp(0.0, 90.0);
      _smoothedCompass3dRoll = rawCompass3dRoll.clamp(-60.0, 60.0);

      _prevRawHeading = rawHeading;
      _prevRawPitch = rawPitch;
      _prevRawRoll = rawRoll;
      _initialized = true;

      return SmoothedOrientation(
        heading: _smoothedHeading,
        pitch: _smoothedPitch,
        roll: _smoothedRoll,
        compass3dPitch: _smoothedCompass3dPitch,
        compass3dRoll: _smoothedCompass3dRoll,
      );
    }

    // -------------------------------------------------------------
    // Stage 1: Jitter Gate (Pre-filter: Spike Rejection & Re-acquisition)
    // -------------------------------------------------------------
    final dRawH = shortestAngleDiff(rawHeading, _prevRawHeading);
    final dRawP = rawPitch - _prevRawPitch;
    final dRawR = rawRoll - _prevRawRoll;

    // Per-axis instant speed calculation from raw sensor deltas
    final instantSpeedH = dRawH.abs() / dt;
    final instantSpeedP = dRawP.abs() / dt;
    final instantSpeedR = dRawR.abs() / dt;

    _recentSpeedH = _recentSpeedH * 0.8 + instantSpeedH * 0.2;
    _recentSpeedP = _recentSpeedP * 0.8 + instantSpeedP * 0.2;
    _recentSpeedR = _recentSpeedR * 0.8 + instantSpeedR * 0.2;

    // Heading spike rejection with re-acquisition
    double filteredRawH = rawHeading;
    if (dRawH.abs() > spikeRejectThreshold) {
      final dCand = shortestAngleDiff(rawHeading, _candidateSpikeH).abs();
      if (_spikeCountH > 0 && dCand < 10.0) {
        _spikeCountH++;
      } else {
        _spikeCountH = 1;
        _candidateSpikeH = rawHeading;
      }

      if (_spikeCountH >= spikeConfirmCount) {
        // Confirmed intentional turn or orientation re-acquisition
        filteredRawH = rawHeading;
        _prevRawHeading = rawHeading;
        _spikeCountH = 0;
      } else {
        filteredRawH = _prevRawHeading;
      }
    } else {
      _spikeCountH = 0;
      _prevRawHeading = rawHeading;
    }

    // Pitch spike rejection with re-acquisition
    double filteredRawP = rawPitch;
    if (dRawP.abs() > spikeRejectThreshold) {
      final dCand = (rawPitch - _candidateSpikeP).abs();
      if (_spikeCountP > 0 && dCand < 10.0) {
        _spikeCountP++;
      } else {
        _spikeCountP = 1;
        _candidateSpikeP = rawPitch;
      }

      if (_spikeCountP >= spikeConfirmCount) {
        filteredRawP = rawPitch;
        _prevRawPitch = rawPitch;
        _spikeCountP = 0;
      } else {
        filteredRawP = _prevRawPitch;
      }
    } else {
      _spikeCountP = 0;
      _prevRawPitch = rawPitch;
    }

    // Roll spike rejection with re-acquisition
    double filteredRawR = rawRoll;
    if (dRawR.abs() > spikeRejectThreshold) {
      final dCand = (rawRoll - _candidateSpikeR).abs();
      if (_spikeCountR > 0 && dCand < 10.0) {
        _spikeCountR++;
      } else {
        _spikeCountR = 1;
        _candidateSpikeR = rawRoll;
      }

      if (_spikeCountR >= spikeConfirmCount) {
        filteredRawR = rawRoll;
        _prevRawRoll = rawRoll;
        _spikeCountR = 0;
      } else {
        filteredRawR = _prevRawRoll;
      }
    } else {
      _spikeCountR = 0;
      _prevRawRoll = rawRoll;
    }

    // Per-axis Adaptive Deadband
    final speedNormH = (_recentSpeedH / 8.0).clamp(0.0, 1.0);
    final speedNormP = (_recentSpeedP / 8.0).clamp(0.0, 1.0);
    final speedNormR = (_recentSpeedR / 8.0).clamp(0.0, 1.0);

    final deadbandH = deadbandMax + (deadbandMin - deadbandMax) * speedNormH;
    final deadbandP = deadbandMax + (deadbandMin - deadbandMax) * speedNormP;
    final deadbandR = deadbandMax + (deadbandMin - deadbandMax) * speedNormR;

    if (shortestAngleDiff(filteredRawH, _smoothedHeading).abs() < deadbandH) {
      filteredRawH = _smoothedHeading;
    }
    if ((filteredRawP - _smoothedPitch).abs() < deadbandP) {
      filteredRawP = _smoothedPitch;
    }
    if ((filteredRawR - _smoothedRoll).abs() < deadbandR) {
      filteredRawR = _smoothedRoll;
    }

    // -------------------------------------------------------------
    // Stage 2: Adaptive EMA (Per-Axis Frequency-Dependent Smoothing)
    // -------------------------------------------------------------
    final tH = ((_recentSpeedH - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);
    final tP = ((_recentSpeedP - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);
    final tR = ((_recentSpeedR - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);

    final alphaH = alphaMin + (alphaMax - alphaMin) * tH;
    final alphaP = alphaMin + (alphaMax - alphaMin) * tP;
    final alphaR = alphaMin + (alphaMax - alphaMin) * tR;

    final targetDiffH = shortestAngleDiff(filteredRawH, _smoothedHeading);
    final targetDiffP = filteredRawP - _smoothedPitch;
    final targetDiffR = filteredRawR - _smoothedRoll;

    double velH = targetDiffH * alphaH;
    double velP = targetDiffP * alphaP;
    double velR = targetDiffR * alphaR;

    // -------------------------------------------------------------
    // Stage 3: Velocity Damping (Overshoot Prevention)
    // -------------------------------------------------------------
    if (_prevVelocityH != 0 && (velH > 0) != (_prevVelocityH > 0)) {
      velH *= overshootDamp;
    }
    if (_prevVelocityP != 0 && (velP > 0) != (_prevVelocityP > 0)) {
      velP *= overshootDamp;
    }
    if (_prevVelocityR != 0 && (velR > 0) != (_prevVelocityR > 0)) {
      velR *= overshootDamp;
    }

    _prevVelocityH = velH;
    _prevVelocityP = velP;
    _prevVelocityR = velR;

    _smoothedHeading = (_smoothedHeading + velH + 360.0) % 360.0;
    _smoothedPitch = (_smoothedPitch + velP).clamp(-85.0, 85.0);
    _smoothedRoll = (_smoothedRoll + velR).clamp(-90.0, 90.0);

    // Compass 3D smoothing
    final dC3dPitch = rawCompass3dPitch - _smoothedCompass3dPitch;
    final dC3dRoll = rawCompass3dRoll - _smoothedCompass3dRoll;
    _smoothedCompass3dPitch =
        (_smoothedCompass3dPitch + dC3dPitch * alphaP).clamp(0.0, 90.0);
    _smoothedCompass3dRoll =
        (_smoothedCompass3dRoll + dC3dRoll * alphaR).clamp(-60.0, 60.0);

    return SmoothedOrientation(
      heading: _smoothedHeading,
      pitch: _smoothedPitch,
      roll: _smoothedRoll,
      compass3dPitch: _smoothedCompass3dPitch,
      compass3dRoll: _smoothedCompass3dRoll,
    );
  }
}

/// Compass sensor calibration and accuracy level.
enum CompassAccuracy {
  /// Unreliable / severely uncalibrated (hard-iron distortion). Figure-8 motion required.
  unreliable,

  /// Low accuracy (sensor requires figure-8 motion).
  low,

  /// Medium accuracy.
  medium,

  /// High accuracy (fully calibrated).
  high,
}

/// Device mount inversion mode.
enum InversionMode {
  /// Automatically infer inversion status via accelerometer Y threshold.
  auto,

  /// Enforce normal upright orientation (manual override).
  normal,

  /// Enforce inverted/upside-down orientation (manual override).
  inverted,
}

/// Singleton service managing shared device compass & accelerometer streams.
///
/// Prevents redundant sensor streams across ARCameraView and Compass3DView,
/// battery drain, and conflicting smoothing states.
class SensorService {
  static SensorService _instance = SensorService._internal();

  factory SensorService() => _instance;

  @visibleForTesting
  static void setMockInstance(SensorService mock) {
    _instance = mock;
  }

  @visibleForTesting
  SensorService.forTesting({
    Stream<CompassEvent>? compassStream,
    Stream<AccelerometerEvent>? accelStream,
    this.samplingPeriod = SensorInterval.gameInterval,
  })  : _customCompassStream = compassStream,
        _customAccelStream = accelStream {
    _initDefaults();
  }

  SensorService._internal()
      : samplingPeriod = SensorInterval.gameInterval,
        _customCompassStream = null,
        _customAccelStream = null {
    _initDefaults();
  }

  void _initDefaults() {
    _smoother = SensorSmoother();
  }

  final Stream<CompassEvent>? _customCompassStream;
  final Stream<AccelerometerEvent>? _customAccelStream;
  final Duration samplingPeriod;

  late SensorSmoother _smoother;

  final ValueNotifier<double> heading = ValueNotifier<double>(0.0);
  final ValueNotifier<double> pitch = ValueNotifier<double>(0.0);
  final ValueNotifier<double> roll = ValueNotifier<double>(0.0);
  final ValueNotifier<double> compass3dPitch = ValueNotifier<double>(0.0);
  final ValueNotifier<double> compass3dRoll = ValueNotifier<double>(0.0);
  final ValueNotifier<Quaternion> orientation =
      ValueNotifier<Quaternion>(Quaternion.identity());
  final ValueNotifier<Matrix3> viewMatrix =
      ValueNotifier<Matrix3>(Matrix3.identity());

  /// Compass accuracy level evaluated from Android HAL or iOS CoreLocation.
  final ValueNotifier<CompassAccuracy> compassAccuracy =
      ValueNotifier<CompassAccuracy>(CompassAccuracy.high);

  /// Raw accuracy value reported by underlying platform (Android 0..3, iOS degrees error).
  final ValueNotifier<double?> rawAccuracy = ValueNotifier<double?>(null);

  /// User manual heading calibration offset in degrees [-180.0, +180.0].
  final ValueNotifier<double> calibrationOffset = ValueNotifier<double>(0.0);

  final ValueNotifier<bool> isSensorActive = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isAvailable = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isUpsideDown = ValueNotifier<bool>(false);
  final ValueNotifier<InversionMode> inversionMode =
      ValueNotifier<InversionMode>(InversionMode.normal);

  bool get autoDetectUpsideDown => inversionMode.value == InversionMode.auto;
  set autoDetectUpsideDown(bool value) {
    if (value) {
      inversionMode.value = InversionMode.auto;
    } else {
      inversionMode.value =
          isUpsideDown.value ? InversionMode.inverted : InversionMode.normal;
    }
  }

  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _smoothTimer;

  int _listenerCount = 0;

  double _rawTargetHeading = 0.0;
  double _rawTargetPitch = 0.0;
  double _rawTargetRoll = 0.0;
  double _rawTargetC3dPitch = 0.0;
  double _rawTargetC3dRoll = 0.0;

  double _fltAccelX = 0.0;
  double _fltAccelY = 0.0;
  double _fltAccelZ = 0.0;
  bool _hasAccelPrev = false;

  bool _hasHeadingSample = false;
  bool _hasAccelSample = false;

  int get subscriberCount => _listenerCount;

  /// Parses raw accuracy values into standardized CompassAccuracy enum.
  /// Handles both Android status constants (0..3) and iOS degrees uncertainty.
  static CompassAccuracy parseAccuracy(double? raw) {
    if (raw == null || raw < 0) return CompassAccuracy.unreliable;
    // Android SensorManager status constants (0=unreliable, 1=low, 2=med, 3=high)
    if (raw <= 3.0) {
      if (raw == 0.0) return CompassAccuracy.unreliable;
      if (raw == 1.0) return CompassAccuracy.low;
      if (raw == 2.0) return CompassAccuracy.medium;
      return CompassAccuracy.high;
    }
    // iOS deviation in degrees
    if (raw <= 15.0) return CompassAccuracy.high;
    if (raw <= 25.0) return CompassAccuracy.medium;
    if (raw <= 45.0) return CompassAccuracy.low;
    return CompassAccuracy.unreliable;
  }

  /// Sets manual calibration yaw offset in degrees.
  void setCalibrationOffset(double offset) {
    final normalized = ((offset % 360.0) + 540.0) % 360.0 - 180.0;
    final delta = normalized - calibrationOffset.value;
    calibrationOffset.value = normalized;
    if (_hasHeadingSample) {
      _rawTargetHeading = (_rawTargetHeading + delta + 360.0) % 360.0;
      _smoother.reseedHeading(delta);
      heading.value = (_smoother.smoothedHeading + 360.0) % 360.0;
    }
  }

  /// Nudges manual calibration by [deltaDeg] (e.g. +1.0°, -5.0°).
  void nudgeCalibration(double deltaDeg) {
    setCalibrationOffset(calibrationOffset.value + deltaDeg);
  }

  /// Clears manual calibration offset.
  void resetCalibration() {
    setCalibrationOffset(0.0);
  }

  /// Aligns current heading to a known landmark/celestial azimuth (e.g. Sun azimuth).
  void alignToKnownAzimuth(double knownAzimuth) {
    // Current untrimmed heading:
    final untrimmed = ((heading.value - calibrationOffset.value) % 360.0 + 360.0) % 360.0;
    // We want: untrimmed + newOffset = knownAzimuth
    final neededOffset = knownAzimuth - untrimmed;
    setCalibrationOffset(neededOffset);
  }

  /// Normalizes compass heading across platforms.
  /// flutter_compass on both Android and iOS reports standard clockwise compass heading
  /// (North = 0°, East = 90°, South = 180°, West = 270°).
  static double normalizeHeadingForPlatform(double rawHeading, {bool? isAndroid}) {
    return (rawHeading % 360.0 + 360.0) % 360.0;
  }

  /// Explicitly apply inversion state and reseed smoother.
  void _applyInversion(bool inverted) {
    if (isUpsideDown.value != inverted) {
      isUpsideDown.value = inverted;
      if (_hasHeadingSample) {
        _rawTargetHeading = (_rawTargetHeading + 180.0) % 360.0;
      }
      _smoother.reseedHeading(180.0);
      heading.value = (_smoother.smoothedHeading + 360.0) % 360.0;
    }
  }

  /// Sets device mount inversion mode.
  void setInversionMode(InversionMode mode) {
    inversionMode.value = mode;
    if (mode == InversionMode.inverted) {
      _applyInversion(true);
    } else if (mode == InversionMode.normal) {
      _applyInversion(false);
    }
  }

  /// Cycles between Auto -> Inverted -> Normal -> Auto.
  void cycleInversionMode() {
    switch (inversionMode.value) {
      case InversionMode.auto:
        setInversionMode(InversionMode.inverted);
        break;
      case InversionMode.inverted:
        setInversionMode(InversionMode.normal);
        break;
      case InversionMode.normal:
        setInversionMode(InversionMode.auto);
        break;
    }
  }

  /// Set upside down mount status manually, locking mode out of auto.
  void setUpsideDown(bool inverted) {
    setInversionMode(
      inverted ? InversionMode.inverted : InversionMode.normal,
    );
  }

  /// Toggle upside down mount status manually.
  void toggleUpsideDown() {
    setUpsideDown(!isUpsideDown.value);
  }

  /// Ensures platform permissions required for device orientation/compass
  /// calculations are granted.
  /// If newly acquired and sensors are active, cleanly restarts streams so Android
  /// SensorManager and fused orientation provider register with full permissions.
  Future<bool> ensurePermissions({
    Future<LocationPermission> Function()? permissionChecker,
    Future<LocationPermission> Function()? permissionRequester,
  }) async {
    if (_customCompassStream != null) return true;

    try {
      final check = permissionChecker ?? Geolocator.checkPermission;
      final request = permissionRequester ?? Geolocator.requestPermission;

      LocationPermission perm = await check();
      if (perm == LocationPermission.denied) {
        perm = await request();
      }
      if (perm == LocationPermission.whileInUse || perm == LocationPermission.always) {
        if (_listenerCount > 0) {
          _stopStreams();
          _startStreams();
        }
        return true;
      }
    } catch (e) {
      debugPrint("Compass permission verification fallback: $e");
    }
    return false;
  }

  /// Start sensor subscriptions. Increment subscriber count.
  void start() {
    _listenerCount++;
    if (_listenerCount == 1) {
      _startStreams();
    }
  }

  /// Stop sensor subscriptions when all subscribers release.
  void stop() {
    if (_listenerCount > 0) {
      _listenerCount--;
    }
    if (_listenerCount == 0) {
      _stopStreams();
    }
  }

  /// Force stop regardless of subscriber count.
  void forceStop() {
    _listenerCount = 0;
    _stopStreams();
  }

  void _startStreams() {
    isSensorActive.value = true;
    _smoother.reset();

    final compassEvents = _customCompassStream ?? FlutterCompass.events;
    if (compassEvents != null) {
      _compassSub = compassEvents.listen(
        (CompassEvent event) {
          if (event.heading != null) {
            double h = normalizeHeadingForPlatform(event.heading!);
            h = (h + calibrationOffset.value + 360.0) % 360.0;
            if (isUpsideDown.value) {
              h = (h + 180.0) % 360.0;
            }
            _rawTargetHeading = h;
            _hasHeadingSample = true;
            isAvailable.value = true;
          }
          if (event.accuracy != null) {
            rawAccuracy.value = event.accuracy;
            compassAccuracy.value = parseAccuracy(event.accuracy);
          }
        },
        onError: (_) {
          isAvailable.value = false;
        },
      );
    }

    final accelEvents = _customAccelStream ??
        accelerometerEventStream(samplingPeriod: samplingPeriod);
    _accelSub = accelEvents.listen((AccelerometerEvent event) {
      final mag = math.sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      if (mag < 0.5) return; // Ignore free-fall

      if (inversionMode.value == InversionMode.auto) {
        // Hysteresis: flip to upside-down when Y < -7.5 m/s² (phone held completely upside down)
        // flip back to upright when Y > 3.5 m/s²
        if (event.y < -7.5 && !isUpsideDown.value) {
          _applyInversion(true);
        } else if (event.y > 3.5 && isUpsideDown.value) {
          _applyInversion(false);
        }
      }

      if (!_hasAccelPrev) {
        _fltAccelX = event.x;
        _fltAccelY = event.y;
        _fltAccelZ = event.z;
        _hasAccelPrev = true;
      } else {
        // Low-pass filter to attenuate 8-12 Hz hand tremors while preserving static orientation.
        // Apply stronger damping on lateral X-axis to reject arm pan acceleration during camera sweeps.
        const accelFilterWeight = 0.20;
        const accelFilterWeightX = 0.08;
        _fltAccelX = _fltAccelX * (1.0 - accelFilterWeightX) + event.x * accelFilterWeightX;
        _fltAccelY = _fltAccelY * (1.0 - accelFilterWeight) + event.y * accelFilterWeight;
        _fltAccelZ = _fltAccelZ * (1.0 - accelFilterWeight) + event.z * accelFilterWeight;
      }

      final effY = isUpsideDown.value ? -_fltAccelY : _fltAccelY;
      final effX = isUpsideDown.value ? -_fltAccelX : _fltAccelX;
      final effZ = _fltAccelZ;

      // AR Camera elevation pitch & roll (portrait camera view)
      // At horizon upright (y ≈ 9.8, z ≈ 0): pitch = 0°
      // Up to zenith (z ≈ -9.8, y ≈ 0): pitch = +90°
      // Down to nadir (z ≈ +9.8, y ≈ 0): pitch = -90°
      final arPitchDeg = math.atan2(-effZ, effY) * 180.0 / math.pi;
      final rawArRollDeg = math.atan2(effX, effY) * 180.0 / math.pi;

      // Deadband small roll deviations (< 6.0°) caused by natural hand tremor,
      // wrist biomechanics, and lateral arm panning acceleration.
      // This keeps the AR celestial sphere locked level with the horizon,
      // while smoothly preserving intentional landscape rotation (> 6.0°).
      double arRollDeg = rawArRollDeg;
      if (arRollDeg.abs() < 6.0) {
        arRollDeg = 0.0;
      } else {
        arRollDeg = (arRollDeg - (arRollDeg > 0 ? 6.0 : -6.0)) * 0.85;
      }

      _rawTargetPitch = arPitchDeg.clamp(-85.0, 85.0);
      _rawTargetRoll = arRollDeg.clamp(-90.0, 90.0);

      // Compass 3D hemisphere pitch & roll:
      // When phone lies flat face up: event.z ≈ 9.8, y ≈ 0 -> pitch = 0°
      // When lifted upright: event.y ≈ 9.8, z ≈ 0 -> pitch = 90°
      final c3dPitchDeg = math.atan2(effY, effZ.abs()) * 180.0 / math.pi;
      final c3dRollDeg = math.atan2(
            effX,
            math.sqrt(effY * effY + effZ * effZ),
          ) *
          180.0 /
          math.pi;

      _rawTargetC3dPitch = c3dPitchDeg.clamp(0.0, 90.0);
      _rawTargetC3dRoll = c3dRollDeg.clamp(-60.0, 60.0);

      _hasAccelSample = true;
      isAvailable.value = true;
    });

    // 50 FPS smoothing ticker (20ms)
    _smoothTimer = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (!_hasHeadingSample && !_hasAccelSample) return;

      final smoothed = _smoother.update(
        rawHeading: _rawTargetHeading,
        rawPitch: _rawTargetPitch,
        rawRoll: _rawTargetRoll,
        rawCompass3dPitch: _rawTargetC3dPitch,
        rawCompass3dRoll: _rawTargetC3dRoll,
        dt: 0.02,
      );

      heading.value = smoothed.heading;
      pitch.value = smoothed.pitch;
      roll.value = smoothed.roll;
      compass3dPitch.value = smoothed.compass3dPitch;
      compass3dRoll.value = smoothed.compass3dRoll;

      final vMat = computeViewMatrix(
        smoothed.heading,
        smoothed.pitch,
        smoothed.roll,
      );
      viewMatrix.value = vMat;
      orientation.value = computeOrientationQuaternion(
        smoothed.heading,
        smoothed.pitch,
        smoothed.roll,
      );
    });
  }

  /// Construct right-handed orientation quaternion (det = +1).
  static Quaternion computeOrientationQuaternion(
    double headingDeg,
    double pitchDeg,
    double rollDeg,
  ) {
    final hR = headingDeg * math.pi / 180.0;
    final pR = pitchDeg * math.pi / 180.0;
    final rR = rollDeg * math.pi / 180.0;

    final cosP = math.cos(pR);
    final sinP = math.sin(pR);
    final cosH = math.cos(hR);
    final sinH = math.sin(hR);

    final fx = cosP * sinH;
    final fy = cosP * cosH;
    final fz = sinP;

    final u0x = -sinP * sinH;
    final u0y = -sinP * cosH;
    final u0z = cosP;

    final r0x = cosH;
    final r0y = -sinH;
    const r0z = 0.0;

    final cosR = math.cos(rR);
    final sinR = math.sin(rR);

    final rx = cosR * r0x + sinR * u0x;
    final ry = cosR * r0y + sinR * u0y;
    final rz = cosR * r0z + sinR * u0z;

    final ux = -sinR * r0x + cosR * u0x;
    final uy = -sinR * r0y + cosR * u0y;
    final uz = -sinR * r0z + cosR * u0z;

    // Right-handed camera basis: (Right, Up, -Forward)
    final rotMat = Matrix3.zero();
    rotMat.setRow(0, Vector3(rx, ry, rz));
    rotMat.setRow(1, Vector3(ux, uy, uz));
    rotMat.setRow(2, Vector3(-fx, -fy, -fz));
    final q = Quaternion.fromRotation(rotMat);
    return q.normalized();
  }

  /// Construct 3x3 camera view matrix in ENU world frame.
  /// Row 0: Camera Right vector
  /// Row 1: Camera Up vector
  /// Row 2: Camera Forward (Optical Axis)
  static Matrix3 computeViewMatrix(
    double headingDeg,
    double pitchDeg,
    double rollDeg,
  ) {
    final hR = headingDeg * math.pi / 180.0;
    final pR = pitchDeg * math.pi / 180.0;
    final rR = rollDeg * math.pi / 180.0;

    final cosP = math.cos(pR);
    final sinP = math.sin(pR);
    final cosH = math.cos(hR);
    final sinH = math.sin(hR);

    final fx = cosP * sinH;
    final fy = cosP * cosH;
    final fz = sinP;

    final u0x = -sinP * sinH;
    final u0y = -sinP * cosH;
    final u0z = cosP;

    final r0x = cosH;
    final r0y = -sinH;
    const r0z = 0.0;

    final cosR = math.cos(rR);
    final sinR = math.sin(rR);

    final rx = cosR * r0x + sinR * u0x;
    final ry = cosR * r0y + sinR * u0y;
    final rz = cosR * r0z + sinR * u0z;

    final ux = -sinR * r0x + cosR * u0x;
    final uy = -sinR * r0y + cosR * u0y;
    final uz = -sinR * r0z + cosR * u0z;

    final mat = Matrix3.zero();
    mat.setRow(0, Vector3(rx, ry, rz));
    mat.setRow(1, Vector3(ux, uy, uz));
    mat.setRow(2, Vector3(fx, fy, fz));
    return mat;
  }

  void _stopStreams() {
    isSensorActive.value = false;
    _compassSub?.cancel();
    _compassSub = null;
    _accelSub?.cancel();
    _accelSub = null;
    _smoothTimer?.cancel();
    _smoothTimer = null;
    _hasHeadingSample = false;
    _hasAccelSample = false;
    _hasAccelPrev = false;
  }
}
