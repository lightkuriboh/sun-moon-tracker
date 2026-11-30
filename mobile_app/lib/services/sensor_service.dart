import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vector_math/vector_math_64.dart';

/// Represents a 3-axis smoothed orientation in degrees.
class SmoothedOrientation {
  final double heading; // 0.0 to 360.0
  final double pitch; // -90.0 to +90.0 (AR elevation)
  final double roll; // -180.0 to +180.0 (AR roll)
  final double compass3dHeading; // 0.0 to 360.0 (flat-safe compass heading)
  final double compass3dPitch; // 0.0 to 90.0 (Compass 3D view pitch)
  final double compass3dRoll; // -60.0 to +60.0 (Compass 3D view roll)

  const SmoothedOrientation({
    required this.heading,
    required this.pitch,
    required this.roll,
    double? compass3dHeading,
    this.compass3dPitch = 0.0,
    this.compass3dRoll = 0.0,
  }) : compass3dHeading = compass3dHeading ?? heading;

  @override
  String toString() =>
      'SmoothedOrientation(heading: ${heading.toStringAsFixed(1)}°, pitch: ${pitch.toStringAsFixed(1)}°, roll: ${roll.toStringAsFixed(1)}°)';
}

/// Atomic pose snapshot emitted once per display frame.
/// Avoids redundant multi-notifier listener invocations per tick.
class PoseSnapshot {
  final double heading;
  final double pitch;
  final double roll;
  final double compass3dHeading;
  final double compass3dPitch;
  final double compass3dRoll;
  final Matrix3 viewMatrix;
  final Quaternion orientation;
  final bool isHardwareQuaternion;

  const PoseSnapshot({
    required this.heading,
    required this.pitch,
    required this.roll,
    required this.compass3dHeading,
    required this.compass3dPitch,
    required this.compass3dRoll,
    required this.viewMatrix,
    required this.orientation,
    this.isHardwareQuaternion = false,
  });

  factory PoseSnapshot.initial() => PoseSnapshot(
        heading: 0.0,
        pitch: 0.0,
        roll: 0.0,
        compass3dHeading: 0.0,
        compass3dPitch: 0.0,
        compass3dRoll: 0.0,
        viewMatrix: SensorService.computeViewMatrix(0.0, 0.0, 0.0),
        orientation: Quaternion.identity(),
      );
}

/// Raw sample from the native hardware-fused 3D rotation vector channel.
/// Represents unit quaternion [qx, qy, qz, qw] mapping device frame to Earth ENU.
class RotationVectorSample {
  final double qx;
  final double qy;
  final double qz;
  final double qw;
  final double accuracy;
  final double screenRotationDeg;
  final bool isTrueNorth;

  const RotationVectorSample({
    required this.qx,
    required this.qy,
    required this.qz,
    required this.qw,
    this.accuracy = 3.0,
    this.screenRotationDeg = 0.0,
    this.isTrueNorth = false,
  });

  static RotationVectorSample? fromChannelEvent(dynamic event) {
    if (event is List && event.length >= 4) {
      final qx = (event[0] as num).toDouble();
      final qy = (event[1] as num).toDouble();
      final qz = (event[2] as num).toDouble();
      final qw = (event[3] as num).toDouble();
      if (!qx.isFinite || !qy.isFinite || !qz.isFinite || !qw.isFinite) {
        return null;
      }
      final acc = event.length >= 5 ? (event[4] as num).toDouble() : 3.0;
      final rot = event.length >= 6 ? (event[5] as num).toDouble() : 0.0;
      final isTrue = event.length >= 7 ? ((event[6] as num).toDouble() > 0.5) : false;
      return RotationVectorSample(
        qx: qx,
        qy: qy,
        qz: qz,
        qw: qw,
        accuracy: acc,
        screenRotationDeg: rot,
        isTrueNorth: isTrue,
      );
    }
    return null;
  }
}

/// 1€-inspired speed-adaptive quaternion SLERP filter on S³.
/// Eliminates hand tremor when stationary while tracking rapid sweeps with ~14ms latency
/// and zero gimbal lock at zenith (+90°) or nadir (-90°).
class QuaternionPoseFilter {
  final double tauStillSec;
  final double tauMoveSec;
  final double speedLowDegPerSec;
  final double speedHighDegPerSec;

  Quaternion _current = Quaternion.identity();
  Quaternion _target = Quaternion.identity();
  Quaternion? _prevTarget;
  double _filteredSpeedDegPerSec = 0.0;
  bool _initialized = false;

  QuaternionPoseFilter({
    this.tauStillSec = 0.085,
    this.tauMoveSec = 0.014,
    this.speedLowDegPerSec = 3.0,
    this.speedHighDegPerSec = 35.0,
  });

  bool get isInitialized => _initialized;
  double get filteredSpeedDegPerSec => _filteredSpeedDegPerSec;
  Quaternion get current => _current;

  void reset() {
    _current = Quaternion.identity();
    _target = Quaternion.identity();
    _prevTarget = null;
    _filteredSpeedDegPerSec = 0.0;
    _initialized = false;
  }

  /// Apply an immediate yaw reseed (e.g. manual trim / Align to Sun) without lag.
  void rotateWorldYawImmediate(double deltaClockwiseDeg) {
    if (!_initialized) return;
    final qYaw = _quatFromZAxisRad(-deltaClockwiseDeg * math.pi / 180.0);
    _current = (qYaw * _current).normalized();
    _target = (qYaw * _target).normalized();
    if (_prevTarget != null) {
      _prevTarget = (qYaw * _prevTarget!).normalized();
    }
  }

  void setTarget(Quaternion qTarget, double dtSec) {
    final normQ = qTarget.normalized();
    if (!_initialized) {
      _current = normQ.clone();
      _target = normQ.clone();
      _prevTarget = normQ.clone();
      _filteredSpeedDegPerSec = 0.0;
      _initialized = true;
      return;
    }

    if (_prevTarget != null && dtSec > 1e-4) {
      final dot = (_prevTarget!.x * normQ.x +
              _prevTarget!.y * normQ.y +
              _prevTarget!.z * normQ.z +
              _prevTarget!.w * normQ.w)
          .abs()
          .clamp(0.0, 1.0);
      final angleDeg = 2.0 * math.acos(dot) * 180.0 / math.pi;
      final instantSpeed = (angleDeg / dtSec).clamp(0.0, 720.0);
      _filteredSpeedDegPerSec = _filteredSpeedDegPerSec * 0.7 + instantSpeed * 0.3;
    }
    _prevTarget = normQ.clone();
    _target = normQ;
  }

  Quaternion step(double dtSec) {
    if (!_initialized) return _current;
    final dt = dtSec.clamp(0.001, 0.1);
    final rawT = ((_filteredSpeedDegPerSec - speedLowDegPerSec) /
            (speedHighDegPerSec - speedLowDegPerSec))
        .clamp(0.0, 1.0);
    // Smoothstep curve for natural acceleration transition
    final smoothT = rawT * rawT * (3.0 - 2.0 * rawT);
    final tau = tauStillSec + (tauMoveSec - tauStillSec) * smoothT;
    final alpha = 1.0 - math.exp(-dt / tau);
    _current = slerp(_current, _target, alpha);
    // Decay speed gently between sensor samples so it settles when phone stops
    _filteredSpeedDegPerSec *= math.exp(-dt / 0.12);
    return _current;
  }

  /// Angular distance in degrees between current smoothed pose and latest target.
  double get angularResidualDeg {
    if (!_initialized) return 0.0;
    final dot = (_current.x * _target.x +
            _current.y * _target.y +
            _current.z * _target.z +
            _current.w * _target.w)
        .abs()
        .clamp(0.0, 1.0);
    return 2.0 * math.acos(dot) * 180.0 / math.pi;
  }

  static Quaternion slerp(Quaternion a, Quaternion b, double t) {
    if (t <= 0.0) return a.clone();
    if (t >= 1.0) return b.clone();

    double bx = b.x, by = b.y, bz = b.z, bw = b.w;
    double cosOmega = a.x * bx + a.y * by + a.z * bz + a.w * bw;
    if (cosOmega < 0.0) {
      cosOmega = -cosOmega;
      bx = -bx;
      by = -by;
      bz = -bz;
      bw = -bw;
    }

    double k0, k1;
    if (cosOmega > 0.9995) {
      k0 = 1.0 - t;
      k1 = t;
    } else {
      final omega = math.acos(cosOmega.clamp(-1.0, 1.0));
      final sinOmega = math.sin(omega);
      k0 = math.sin((1.0 - t) * omega) / sinOmega;
      k1 = math.sin(t * omega) / sinOmega;
    }

    return Quaternion(
      a.x * k0 + bx * k1,
      a.y * k0 + by * k1,
      a.z * k0 + bz * k1,
      a.w * k0 + bw * k1,
    ).normalized();
  }

  static Quaternion _quatFromZAxisRad(double rad) {
    final half = rad * 0.5;
    return Quaternion(0.0, 0.0, math.sin(half), math.cos(half));
  }
}

/// Multi-stage adaptive sensor smoothing filter to eliminate hand-shake jitter
/// while maintaining responsive tracking during intentional sweeping.
/// Used as the fallback filter when hardware 3D rotation vector is unavailable.
class SensorSmoother {
  final double deadbandMin; // e.g. 0.08° during fast motion
  final double deadbandMax; // e.g. 0.25° when stationary
  final double spikeRejectThreshold; // e.g. 30.0° / frame
  final double alphaMin; // e.g. 0.06 (heavy smoothing when still)
  final double alphaMax; // e.g. 0.40 (fast tracking during sweeps)
  final double velocityLow; // e.g. 3.0 °/s
  final double velocityHigh; // e.g. 20.0 °/s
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
    this.deadbandMin = 0.08,
    this.deadbandMax = 0.25,
    this.spikeRejectThreshold = 30.0,
    this.alphaMin = 0.06,
    this.alphaMax = 0.40,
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
    double dt = 0.02,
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
        compass3dHeading: _smoothedHeading,
        compass3dPitch: _smoothedCompass3dPitch,
        compass3dRoll: _smoothedCompass3dRoll,
      );
    }

    // Stage 1: Jitter Gate (Spike Rejection & Re-acquisition)
    final dRawH = shortestAngleDiff(rawHeading, _prevRawHeading);
    final dRawP = rawPitch - _prevRawPitch;
    final dRawR = rawRoll - _prevRawRoll;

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

    // Stage 2: Adaptive EMA (dt-normalized so 60Hz/120Hz displays feel identical)
    final dtScale = (dt / 0.02).clamp(0.25, 2.5);
    double scaleAlpha(double baseAlpha) =>
        (1.0 - math.pow(1.0 - baseAlpha.clamp(0.01, 0.99), dtScale)).toDouble();

    final tH = ((_recentSpeedH - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);
    final tP = ((_recentSpeedP - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);
    final tR = ((_recentSpeedR - velocityLow) / (velocityHigh - velocityLow))
        .clamp(0.0, 1.0);

    final alphaH = scaleAlpha(alphaMin + (alphaMax - alphaMin) * tH);
    final alphaP = scaleAlpha(alphaMin + (alphaMax - alphaMin) * tP);
    final alphaR = scaleAlpha(alphaMin + (alphaMax - alphaMin) * tR);

    final targetDiffH = shortestAngleDiff(filteredRawH, _smoothedHeading);
    final targetDiffP = filteredRawP - _smoothedPitch;
    final targetDiffR = filteredRawR - _smoothedRoll;

    double velH = targetDiffH * alphaH;
    double velP = targetDiffP * alphaP;
    double velR = targetDiffR * alphaR;

    // Stage 3: Velocity Damping (Overshoot Prevention)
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
      compass3dHeading: _smoothedHeading,
      compass3dPitch: _smoothedCompass3dPitch,
      compass3dRoll: _smoothedCompass3dRoll,
    );
  }
}

/// Compass sensor calibration and accuracy level.
enum CompassAccuracy {
  unreliable,
  low,
  medium,
  high,
}

/// Device mount inversion mode.
enum InversionMode {
  auto,
  normal,
  inverted,
}

/// Singleton service managing shared device orientation sensors.
///
/// Prefers native hardware-fused 3D Rotation Vector (Android TYPE_ROTATION_VECTOR /
/// iOS CoreMotion CMDeviceMotion) via EventChannel for zero gimbal lock, gyro-stabilized
/// pitch/roll, and WMM-2025 true-north alignment. Automatically falls back to
/// flutter_compass + accelerometer when the native channel is unavailable.
class SensorService {
  static const EventChannel _nativeOrientationChannel =
      EventChannel('com.landscape.helper/orientation');
  static const MethodChannel _cameraInfoChannel =
      MethodChannel('com.landscape.helper/camera_info');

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
    Stream<RotationVectorSample>? rotationVectorStream,
    this.samplingPeriod = SensorInterval.gameInterval,
  })  : _customCompassStream = compassStream,
        _customAccelStream = accelStream,
        _customRotationStream = rotationVectorStream,
        _isTestInstance = true {
    _initDefaults();
  }

  SensorService._internal()
      : samplingPeriod = SensorInterval.gameInterval,
        _customCompassStream = null,
        _customAccelStream = null,
        _customRotationStream = null,
        _isTestInstance = false {
    _initDefaults();
  }

  void _initDefaults() {
    _smoother = SensorSmoother();
    _quatFilter = QuaternionPoseFilter();
  }

  final Stream<CompassEvent>? _customCompassStream;
  final Stream<AccelerometerEvent>? _customAccelStream;
  final Stream<RotationVectorSample>? _customRotationStream;
  final bool _isTestInstance;
  final Duration samplingPeriod;

  late SensorSmoother _smoother;
  late QuaternionPoseFilter _quatFilter;

  /// Atomic pose snapshot updated once per display frame.
  final ValueNotifier<PoseSnapshot> pose =
      ValueNotifier<PoseSnapshot>(PoseSnapshot.initial());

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

  /// WMM-2025 local magnetic declination in degrees (East positive, West negative).
  /// Applied automatically to magnetic-north sensor sources (Android).
  final ValueNotifier<double> magneticDeclination = ValueNotifier<double>(0.0);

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

  StreamSubscription<dynamic>? _nativeRotSub;
  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _smoothTimer;
  Ticker? _vsyncTicker;
  Duration? _lastTickerElapsed;
  int _lastNativeSampleUs = 0;
  bool _usingNativeQuaternion = false;
  bool _permissionGranted = false;
  bool _samplePending = false;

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
  bool _hasNativeQuatSample = false;

  int get subscriberCount => _listenerCount;
  bool get isUsingHardwareQuaternion => _usingNativeQuaternion;

  /// Queries physical back camera intrinsics (long-edge FOV in degrees, focal length,
  /// physical sensor dimensions) from Android Camera2 / iOS AVFoundation.
  static Future<Map<String, dynamic>?> queryBackCameraIntrinsics({String? cameraId}) async {
    try {
      final res = await _cameraInfoChannel.invokeMethod<dynamic>(
        'getBackCameraIntrinsics',
        cameraId != null ? {'cameraId': cameraId} : null,
      );
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
    } catch (_) {
      // Headless tests or unsupported platforms gracefully return null
    }
    return null;
  }

  /// Parses raw accuracy values into standardized CompassAccuracy enum.
  /// Handles both Android status constants (0..3) and iOS degrees uncertainty.
  static CompassAccuracy parseAccuracy(double? raw) {
    if (raw == null || raw < 0) return CompassAccuracy.unreliable;
    if (raw <= 3.0) {
      if (raw == 0.0) return CompassAccuracy.unreliable;
      if (raw == 1.0) return CompassAccuracy.low;
      if (raw == 2.0) return CompassAccuracy.medium;
      return CompassAccuracy.high;
    }
    if (raw <= 15.0) return CompassAccuracy.high;
    if (raw <= 25.0) return CompassAccuracy.medium;
    if (raw <= 45.0) return CompassAccuracy.low;
    return CompassAccuracy.unreliable;
  }

  /// Sets local WMM-2025 magnetic declination (East positive, West negative).
  void setMagneticDeclination(double declinationDeg) {
    if (!declinationDeg.isFinite) return;
    final clamped = declinationDeg.clamp(-180.0, 180.0);
    final delta = clamped - magneticDeclination.value;
    if (delta.abs() < 1e-4) return;
    magneticDeclination.value = clamped;
    if (_usingNativeQuaternion && _hasNativeQuatSample) {
      _quatFilter.rotateWorldYawImmediate(delta);
    } else if (_hasHeadingSample && defaultTargetPlatform == TargetPlatform.android) {
      _rawTargetHeading = (_rawTargetHeading + delta + 360.0) % 360.0;
      _smoother.reseedHeading(delta);
      heading.value = (_smoother.smoothedHeading + 360.0) % 360.0;
    }
  }

  /// Sets manual calibration yaw offset in degrees.
  void setCalibrationOffset(double offset) {
    final normalized = ((offset % 360.0) + 540.0) % 360.0 - 180.0;
    final delta = normalized - calibrationOffset.value;
    calibrationOffset.value = normalized;
    if (_usingNativeQuaternion && _hasNativeQuatSample) {
      _quatFilter.rotateWorldYawImmediate(delta);
      _emitFromQuaternion(_quatFilter.current);
    } else if (_hasHeadingSample) {
      _rawTargetHeading = (_rawTargetHeading + delta + 360.0) % 360.0;
      _smoother.reseedHeading(delta);
      heading.value = (_smoother.smoothedHeading + 360.0) % 360.0;
      _emitPoseSnapshot(
        h: heading.value,
        p: pitch.value,
        r: roll.value,
        c3dH: heading.value,
        c3dP: compass3dPitch.value,
        c3dR: compass3dRoll.value,
        vMat: computeViewMatrix(heading.value, pitch.value, roll.value),
        quat: computeOrientationQuaternion(heading.value, pitch.value, roll.value),
        hwQuat: false,
      );
    }
  }

  void nudgeCalibration(double deltaDeg) {
    setCalibrationOffset(calibrationOffset.value + deltaDeg);
  }

  void resetCalibration() {
    setCalibrationOffset(0.0);
  }

  void alignToKnownAzimuth(double knownAzimuth) {
    final untrimmed =
        ((heading.value - calibrationOffset.value) % 360.0 + 360.0) % 360.0;
    final neededOffset = knownAzimuth - untrimmed;
    setCalibrationOffset(neededOffset);
  }

  /// Normalizes compass heading across platforms.
  static double normalizeHeadingForPlatform(double rawHeading, {bool? isAndroid}) {
    return (rawHeading % 360.0 + 360.0) % 360.0;
  }

  void _applyInversion(bool inverted) {
    if (isUpsideDown.value != inverted) {
      isUpsideDown.value = inverted;
      if (!_usingNativeQuaternion) {
        if (_hasHeadingSample) {
          _rawTargetHeading = (_rawTargetHeading + 180.0) % 360.0;
        }
        _smoother.reseedHeading(180.0);
        heading.value = (_smoother.smoothedHeading + 360.0) % 360.0;
      }
    }
  }

  void setInversionMode(InversionMode mode) {
    inversionMode.value = mode;
    if (mode == InversionMode.inverted) {
      _applyInversion(true);
    } else if (mode == InversionMode.normal) {
      _applyInversion(false);
    }
  }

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

  void setUpsideDown(bool inverted) {
    setInversionMode(
      inverted ? InversionMode.inverted : InversionMode.normal,
    );
  }

  void toggleUpsideDown() {
    setUpsideDown(!isUpsideDown.value);
  }

  /// Ensures platform permissions required for location/true-north orientation are granted.
  /// Only restarts streams when permission transitions from denied to granted, avoiding
  /// spurious filter resets and stutter on resume or tab switches.
  Future<bool> ensurePermissions({
    Future<LocationPermission> Function()? permissionChecker,
    Future<LocationPermission> Function()? permissionRequester,
  }) async {
    if (_isTestInstance) return true;

    try {
      final check = permissionChecker ?? Geolocator.checkPermission;
      final request = permissionRequester ?? Geolocator.requestPermission;

      LocationPermission perm = await check();
      final wasAlreadyGranted = perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always;
      if (perm == LocationPermission.denied) {
        perm = await request();
      }
      final nowGranted = perm == LocationPermission.whileInUse ||
          perm == LocationPermission.always;
      if (nowGranted) {
        final newlyAcquired = !wasAlreadyGranted && !_permissionGranted;
        _permissionGranted = true;
        if (newlyAcquired && _listenerCount > 0) {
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

  void start() {
    _listenerCount++;
    if (_listenerCount == 1) {
      _startStreams();
    }
  }

  void stop() {
    if (_listenerCount > 0) {
      _listenerCount--;
    }
    if (_listenerCount == 0) {
      _stopStreams();
    }
  }

  void forceStop() {
    _listenerCount = 0;
    _stopStreams();
  }

  void _startStreams() {
    isSensorActive.value = true;
    _smoother.reset();
    _quatFilter.reset();
    _usingNativeQuaternion = false;
    _hasNativeQuatSample = false;
    _lastNativeSampleUs = 0;

    // 1. Try native hardware-fused 3D rotation vector first (Android/iOS or test stream)
    final bool shouldTryNativeChannel = _customRotationStream != null ||
        (!_isTestInstance &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS));

    if (shouldTryNativeChannel) {
      try {
        final Stream<dynamic> rotStream = _customRotationStream ??
            _nativeOrientationChannel.receiveBroadcastStream();
        _nativeRotSub = rotStream.listen(
          (dynamic raw) {
            final sample = raw is RotationVectorSample
                ? raw
                : RotationVectorSample.fromChannelEvent(raw);
            if (sample != null) {
              _handleNativeRotationVector(sample);
            }
          },
          onError: (_) {
            // Silently fall back to flutter_compass + accelerometer
            _nativeRotSub?.cancel();
            _nativeRotSub = null;
          },
          onDone: () {
            _nativeRotSub = null;
          },
        );
      } catch (_) {
        // Channel unavailable in headless tests; fallback streams handle tracking
      }
    }

    // 2. Fallback streams (cancelled automatically once hardware quaternion arrives)
    if (_customRotationStream == null) {
      _startFallbackStreams();
    }

    // 3. Display-synced vsync Ticker in app runtime, or 16ms timer in headless unit tests
    _startFrameLoop();
  }

  void _startFallbackStreams() {
    final compassEvents = _customCompassStream ?? FlutterCompass.events;
    if (compassEvents != null) {
      _compassSub = compassEvents.listen(
        (CompassEvent event) {
          if (_usingNativeQuaternion) return;
          if (event.heading != null) {
            double h = normalizeHeadingForPlatform(event.heading!);
            // Android flutter_compass reports magnetic north; apply WMM declination
            final decl = (!_isTestInstance &&
                    defaultTargetPlatform == TargetPlatform.android)
                ? magneticDeclination.value
                : 0.0;
            h = (h + decl + calibrationOffset.value + 360.0) % 360.0;
            if (isUpsideDown.value) {
              h = (h + 180.0) % 360.0;
            }
            _rawTargetHeading = h;
            _hasHeadingSample = true;
            isAvailable.value = true;
            _wakeFrameLoop();
          }
          if (event.accuracy != null) {
            rawAccuracy.value = event.accuracy;
            compassAccuracy.value = parseAccuracy(event.accuracy);
          }
        },
        onError: (_) {
          if (!_usingNativeQuaternion) {
            isAvailable.value = false;
          }
        },
      );
    }

    final accelEvents = _customAccelStream ??
        accelerometerEventStream(samplingPeriod: samplingPeriod);
    _accelSub = accelEvents.listen((AccelerometerEvent event) {
      if (_usingNativeQuaternion) return;
      final mag = math.sqrt(
        event.x * event.x + event.y * event.y + event.z * event.z,
      );
      if (mag < 0.5) return; // Ignore free-fall

      if (inversionMode.value == InversionMode.auto) {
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
        const accelFilterWeight = 0.28;
        const accelFilterWeightX = 0.14;
        _fltAccelX =
            _fltAccelX * (1.0 - accelFilterWeightX) + event.x * accelFilterWeightX;
        _fltAccelY =
            _fltAccelY * (1.0 - accelFilterWeight) + event.y * accelFilterWeight;
        _fltAccelZ =
            _fltAccelZ * (1.0 - accelFilterWeight) + event.z * accelFilterWeight;
      }

      final effY = isUpsideDown.value ? -_fltAccelY : _fltAccelY;
      final effX = isUpsideDown.value ? -_fltAccelX : _fltAccelX;
      final effZ = _fltAccelZ;

      final arPitchDeg = math.atan2(-effZ, effY) * 180.0 / math.pi;
      final rawArRollDeg = math.atan2(effX, effY) * 180.0 / math.pi;

      // Deadband small lateral panning/tremor roll (< 6.0°), then smoothly blend
      // to true 1:1 horizon roll for deliberate tilts so landscape tilt isn't under-rolled.
      double arRollDeg = rawArRollDeg;
      if (arRollDeg.abs() < 6.0) {
        arRollDeg = 0.0;
      } else {
        final sign = arRollDeg > 0 ? 1.0 : -1.0;
        final excess = arRollDeg.abs() - 6.0;
        // Blend offset back to true angle over [6°, 30°]
        final blend = (excess / 24.0).clamp(0.0, 1.0);
        arRollDeg = sign * (excess + 6.0 * blend);
      }

      _rawTargetPitch = arPitchDeg.clamp(-85.0, 85.0);
      _rawTargetRoll = arRollDeg.clamp(-90.0, 90.0);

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
      _wakeFrameLoop();
    });
  }

  void _handleNativeRotationVector(RotationVectorSample sample) {
    if (!_usingNativeQuaternion) {
      _usingNativeQuaternion = true;
      // Stop redundant fallback streams once hardware-fused 3D quaternion is active
      _compassSub?.cancel();
      _compassSub = null;
      _accelSub?.cancel();
      _accelSub = null;
    }

    final nowUs = DateTime.now().microsecondsSinceEpoch;
    final dtSec = _lastNativeSampleUs > 0
        ? ((nowUs - _lastNativeSampleUs) / 1e6).clamp(0.002, 0.2)
        : 0.016;
    _lastNativeSampleUs = nowUs;

    // 1. Raw device-to-world ENU quaternion from hardware sensor fusion
    var qWd = Quaternion(sample.qx, sample.qy, sample.qz, sample.qw).normalized();

    // 2. Compensate screen rotation (e.g. ROTATION_180 portraitDown) in device frame
    double devRotDeg = sample.screenRotationDeg;
    if (isUpsideDown.value) {
      devRotDeg += 180.0;
    }
    if (devRotDeg.abs() > 0.01) {
      final half = -devRotDeg * math.pi / 360.0;
      qWd = qWd * Quaternion(0.0, 0.0, math.sin(half), math.cos(half));
    }

    // 3. Apply magnetic declination (if magnetic north) + user trim in Earth ENU Z frame
    final decl = sample.isTrueNorth ? 0.0 : magneticDeclination.value;
    final totalYawDeg = decl + calibrationOffset.value;
    if (totalYawDeg.abs() > 0.001) {
      final half = -totalYawDeg * math.pi / 360.0;
      qWd = Quaternion(0.0, 0.0, math.sin(half), math.cos(half)) * qWd;
    }

    _quatFilter.setTarget(qWd.normalized(), dtSec);
    _hasNativeQuatSample = true;
    isAvailable.value = true;
    _wakeFrameLoop();

    rawAccuracy.value = sample.accuracy;
    compassAccuracy.value = parseAccuracy(sample.accuracy);
  }

  void _wakeFrameLoop() {
    _samplePending = true;
    final t = _vsyncTicker;
    if (t != null && !t.isActive) {
      _lastTickerElapsed = null;
      t.start();
    }
  }

  void _idleFrameLoop() {
    final t = _vsyncTicker;
    if (t != null && t.isActive) {
      t.stop();
      _lastTickerElapsed = null;
    }
  }

  void _startFrameLoop() {
    _vsyncTicker?.dispose();
    _vsyncTicker = null;
    _smoothTimer?.cancel();
    _smoothTimer = null;
    _lastTickerElapsed = null;
    _samplePending = false;

    if (!_isTestInstance) {
      // On-demand vsync-aligned Ticker: wakes on sensor arrival, locks to 60/90/120Hz
      // while moving, and idles cleanly once pose converges (zero idle Choreographer wakeups).
      _vsyncTicker = Ticker((Duration elapsed) {
        final double dtSec;
        if (_lastTickerElapsed != null) {
          dtSec = ((elapsed - _lastTickerElapsed!).inMicroseconds / 1e6)
              .clamp(0.004, 0.08);
        } else {
          dtSec = 1.0 / 60.0;
        }
        _lastTickerElapsed = elapsed;
        _onFrameTick(dtSec);
      });
      if (_hasNativeQuatSample || _hasHeadingSample || _hasAccelSample) {
        _wakeFrameLoop();
      }
    } else {
      _smoothTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        _onFrameTick(0.016);
      });
    }
  }

  void _onFrameTick(double dtSec) {
    final hadPending = _samplePending;
    _samplePending = false;

    if (_usingNativeQuaternion) {
      if (!_hasNativeQuatSample) {
        _idleFrameLoop();
        return;
      }
      final qSmooth = _quatFilter.step(dtSec);
      _emitFromQuaternion(qSmooth);
      if (!hadPending && !_samplePending && _quatFilter.angularResidualDeg < 0.01) {
        _idleFrameLoop();
      }
      return;
    }

    if (!_hasHeadingSample && !_hasAccelSample) {
      _idleFrameLoop();
      return;
    }

    final smoothed = _smoother.update(
      rawHeading: _rawTargetHeading,
      rawPitch: _rawTargetPitch,
      rawRoll: _rawTargetRoll,
      rawCompass3dPitch: _rawTargetC3dPitch,
      rawCompass3dRoll: _rawTargetC3dRoll,
      dt: dtSec,
    );

    final vMat = computeViewMatrix(
      smoothed.heading,
      smoothed.pitch,
      smoothed.roll,
    );
    final quat = computeOrientationQuaternion(
      smoothed.heading,
      smoothed.pitch,
      smoothed.roll,
    );

    _emitPoseSnapshot(
      h: smoothed.heading,
      p: smoothed.pitch,
      r: smoothed.roll,
      c3dH: smoothed.compass3dHeading,
      c3dP: smoothed.compass3dPitch,
      c3dR: smoothed.compass3dRoll,
      vMat: vMat,
      quat: quat,
      hwQuat: false,
    );

    if (!hadPending && !_samplePending) {
      final dH = SensorSmoother.shortestAngleDiff(_rawTargetHeading, smoothed.heading).abs();
      final dP = (_rawTargetPitch - smoothed.pitch).abs();
      final dR = (_rawTargetRoll - smoothed.roll).abs();
      if (dH < 0.02 && dP < 0.02 && dR < 0.02) {
        _idleFrameLoop();
      }
    }
  }

  /// Extracts camera view matrix and gimbal-lock-free HUD Euler readouts directly
  /// from a device-to-world ENU unit quaternion [qWd] with zero temporary Vector3 allocations.
  static PoseSnapshot poseFromDeviceQuaternion(Quaternion qWd) {
    final lenSq = qWd.x * qWd.x + qWd.y * qWd.y + qWd.z * qWd.z + qWd.w * qWd.w;
    final invLen = lenSq > 1e-12 ? 1.0 / math.sqrt(lenSq) : 1.0;
    final x = qWd.x * invLen;
    final y = qWd.y * invLen;
    final z = qWd.z * invLen;
    final w = qWd.w * invLen;
    final q = Quaternion(x, y, z, w);

    // Direct Hamilton rotation matrix columns for device axes in Earth ENU:
    //   Right   = q * (+1, 0, 0) * q⁻¹
    //   Up      = q * ( 0,+1, 0) * q⁻¹
    //   Forward = q * ( 0, 0,-1) * q⁻¹  (out the back camera)
    final xx = x * x, yy = y * y, zz = z * z;
    final xy = x * y, xz = x * z, yz = y * z;
    final wx = w * x, wy = w * y, wz = w * z;

    final rx = 1.0 - 2.0 * (yy + zz);
    final ry = 2.0 * (xy + wz);
    final rz = 2.0 * (xz - wy);

    final ux = 2.0 * (xy - wz);
    final uy = 1.0 - 2.0 * (xx + zz);
    final uz = 2.0 * (yz + wx);

    final fx = -2.0 * (xz + wy);
    final fy = -2.0 * (yz - wx);
    final fz = 2.0 * (xx + yy) - 1.0;

    // Matrix3 constructor is column-major: rows are (Right, Up, Forward)
    final vMat = Matrix3(rx, ux, fx, ry, uy, fy, rz, uz, fz);

    // Physical device tilt from horizontal (0° = flat face up, 90° = upright portrait)
    // Screen normal is +Z_dev = -fwd.
    final screenNormalZ = (-fz).clamp(-1.0, 1.0);
    final deviceTilt = math.acos(screenNormalZ) * 180.0 / math.pi;

    // Camera optical elevation pitch (-90° nadir .. 0° horizon .. +90° zenith)
    final pitchDeg = math.asin(fz.clamp(-1.0, 1.0)) * 180.0 / math.pi;

    // Smooth flat-to-upright compass heading (eliminates flat-phone singularity)
    final tTilt = (deviceTilt / 45.0).clamp(0.0, 1.0);
    final aimX = (1.0 - tTilt) * ux + tTilt * fx;
    final aimY = (1.0 - tTilt) * uy + tTilt * fy;
    final compassHeading = (math.atan2(aimX, aimY) * 180.0 / math.pi + 360.0) % 360.0;

    // Camera boresight heading (blends cleanly near flat or zenith)
    double camHeading;
    final horizFwdLen = math.sqrt(fx * fx + fy * fy);
    if (deviceTilt < 15.0 || horizFwdLen < 0.08) {
      camHeading = compassHeading;
    } else {
      final rawCamH = (math.atan2(fx, fy) * 180.0 / math.pi + 360.0) % 360.0;
      if (deviceTilt < 35.0) {
        final blend = (deviceTilt - 15.0) / 20.0;
        final diff = SensorSmoother.shortestAngleDiff(rawCamH, compassHeading);
        camHeading = (compassHeading + diff * blend + 360.0) % 360.0;
      } else {
        camHeading = rawCamH;
      }
    }

    // Bank roll around optical axis (attenuated to 0 when flat on a table)
    double rollDeg = 0.0;
    if (deviceTilt > 5.0 && horizFwdLen > 0.08) {
      final rawRoll = math.atan2(rz, uz) * 180.0 / math.pi;
      final rollWeight = ((deviceTilt - 5.0) / 20.0).clamp(0.0, 1.0);
      rollDeg = rawRoll * rollWeight;
    }

    final c3dPitch = deviceTilt.clamp(0.0, 90.0);
    final c3dRoll = (rollDeg * (deviceTilt < 15.0 ? 0.0 : 1.0)).clamp(-60.0, 60.0);

    return PoseSnapshot(
      heading: camHeading,
      pitch: pitchDeg,
      roll: rollDeg,
      compass3dHeading: compassHeading,
      compass3dPitch: c3dPitch,
      compass3dRoll: c3dRoll,
      viewMatrix: vMat,
      orientation: q,
      isHardwareQuaternion: true,
    );
  }

  void _emitFromQuaternion(Quaternion qWd) {
    final snap = poseFromDeviceQuaternion(qWd);
    _emitPoseSnapshot(
      h: snap.heading,
      p: snap.pitch,
      r: snap.roll,
      c3dH: snap.compass3dHeading,
      c3dP: snap.compass3dPitch,
      c3dR: snap.compass3dRoll,
      vMat: snap.viewMatrix,
      quat: snap.orientation,
      hwQuat: true,
    );
  }

  void _emitPoseSnapshot({
    required double h,
    required double p,
    required double r,
    required double c3dH,
    required double c3dP,
    required double c3dR,
    required Matrix3 vMat,
    required Quaternion quat,
    required bool hwQuat,
  }) {
    final snap = PoseSnapshot(
      heading: h,
      pitch: p,
      roll: r,
      compass3dHeading: c3dH,
      compass3dPitch: c3dP,
      compass3dRoll: c3dR,
      viewMatrix: vMat,
      orientation: quat,
      isHardwareQuaternion: hwQuat,
    );
    if ((heading.value - h).abs() >= 1e-4) heading.value = h;
    if ((pitch.value - p).abs() >= 1e-4) pitch.value = p;
    if ((roll.value - r).abs() >= 1e-4) roll.value = r;
    if ((compass3dPitch.value - c3dP).abs() >= 1e-4) compass3dPitch.value = c3dP;
    if ((compass3dRoll.value - c3dR).abs() >= 1e-4) compass3dRoll.value = c3dR;
    viewMatrix.value = vMat;
    orientation.value = quat;
    // Emit atomic pose last so listeners see fully consistent individual fields too
    pose.value = snap;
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
    _nativeRotSub?.cancel();
    _nativeRotSub = null;
    _compassSub?.cancel();
    _compassSub = null;
    _accelSub?.cancel();
    _accelSub = null;
    _smoothTimer?.cancel();
    _smoothTimer = null;
    _vsyncTicker?.dispose();
    _vsyncTicker = null;
    _lastTickerElapsed = null;
    _hasHeadingSample = false;
    _hasAccelSample = false;
    _hasAccelPrev = false;
    _hasNativeQuatSample = false;
    _usingNativeQuaternion = false;
  }
}
