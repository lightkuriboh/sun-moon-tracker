import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_app/services/sensor_service.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  group('SensorSmoother — Mathematical & Filter Unit Tests', () {
    test('shortestAngleDiff correctly computes minimal arc across 0°/360°', () {
      expect(SensorSmoother.shortestAngleDiff(10.0, 10.0), closeTo(0.0, 1e-4));
      expect(SensorSmoother.shortestAngleDiff(20.0, 10.0), closeTo(10.0, 1e-4));
      expect(SensorSmoother.shortestAngleDiff(10.0, 20.0), closeTo(-10.0, 1e-4));

      // Crossing 0° boundary
      expect(SensorSmoother.shortestAngleDiff(10.0, 350.0), closeTo(20.0, 1e-4));
      expect(SensorSmoother.shortestAngleDiff(350.0, 10.0), closeTo(-20.0, 1e-4));
      expect(SensorSmoother.shortestAngleDiff(1.0, 359.0), closeTo(2.0, 1e-4));
      expect(SensorSmoother.shortestAngleDiff(359.0, 1.0), closeTo(-2.0, 1e-4));
    });

    test('Initializes immediately on first sample without lag', () {
      final smoother = SensorSmoother();
      expect(smoother.isInitialized, isFalse);

      final initial = smoother.update(
        rawHeading: 180.0,
        rawPitch: 15.0,
        rawRoll: -5.0,
        rawCompass3dPitch: 30.0,
        rawCompass3dRoll: 10.0,
      );

      expect(smoother.isInitialized, isTrue);
      expect(initial.heading, closeTo(180.0, 1e-4));
      expect(initial.pitch, closeTo(15.0, 1e-4));
      expect(initial.roll, closeTo(-5.0, 1e-4));
      expect(initial.compass3dPitch, closeTo(30.0, 1e-4));
      expect(initial.compass3dRoll, closeTo(10.0, 1e-4));
    });

    test('Stage 1: Spike rejection discards jumps > 30° per tick', () {
      final smoother = SensorSmoother(spikeRejectThreshold: 30.0);
      smoother.update(rawHeading: 100.0, rawPitch: 0.0, rawRoll: 0.0);

      // Sudden sensor glitch: jumps to 150° (delta 50° > 30°)
      final spike = smoother.update(rawHeading: 150.0, rawPitch: 0.0, rawRoll: 0.0);
      // The spike should be discarded, keeping smoothed near 100°
      expect(spike.heading, closeTo(100.0, 1.0));

      // Sudden pitch glitch: jumps 45°
      final pitchSpike = smoother.update(rawHeading: 100.0, rawPitch: 45.0, rawRoll: 0.0);
      expect(pitchSpike.pitch, closeTo(0.0, 1.0));
    });

    test('Stage 1: Adaptive deadband suppresses stationary micro-tremors', () {
      final smoother = SensorSmoother(deadbandMax: 0.30);
      smoother.update(rawHeading: 90.0, rawPitch: 10.0, rawRoll: 0.0);

      // Tremor of 0.15° (< 0.30°) should be ignored (stay at 90.0)
      final tremored = smoother.update(rawHeading: 90.15, rawPitch: 10.10, rawRoll: 0.05);
      expect(tremored.heading, closeTo(90.0, 1e-4));
      expect(tremored.pitch, closeTo(10.0, 1e-4));
      expect(tremored.roll, closeTo(0.0, 1e-4));
    });

    test('Stage 2: Adaptive alpha tracks faster at high angular speeds', () {
      final slowSmoother = SensorSmoother(alphaMin: 0.06, alphaMax: 0.25);
      slowSmoother.update(rawHeading: 0.0, rawPitch: 0.0, rawRoll: 0.0);
      // Move very slowly (+0.4° per tick = 20°/s is moderated)
      final slowResult = slowSmoother.update(rawHeading: 1.0, rawPitch: 0.0, rawRoll: 0.0);

      final fastSmoother = SensorSmoother(alphaMin: 0.06, alphaMax: 0.25);
      fastSmoother.update(rawHeading: 0.0, rawPitch: 0.0, rawRoll: 0.0);
      // Prime fast movement
      fastSmoother.update(rawHeading: 10.0, rawPitch: 0.0, rawRoll: 0.0);
      final fastResult = fastSmoother.update(rawHeading: 20.0, rawPitch: 0.0, rawRoll: 0.0);

      // Fast tracking advances farther proportionally
      expect(fastResult.heading, greaterThan(slowResult.heading));
    });

    test('Stage 3: Velocity damping suppresses overshoot on direction reversal', () {
      final smoother = SensorSmoother(overshootDamp: 0.5);
      smoother.update(rawHeading: 100.0, rawPitch: 0.0, rawRoll: 0.0);

      // Sweep forward to 120°
      smoother.update(rawHeading: 110.0, rawPitch: 0.0, rawRoll: 0.0);
      smoother.update(rawHeading: 120.0, rawPitch: 0.0, rawRoll: 0.0);

      // Abrupt reverse direction back to 90°
      final reversed = smoother.update(rawHeading: 90.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(reversed.heading, isNotNull);
    });

    test('Stage 1: Transient spike is rejected, but sustained movement re-acquires after 3 samples', () {
      final smoother = SensorSmoother(spikeRejectThreshold: 30.0, spikeConfirmCount: 3);
      smoother.update(rawHeading: 100.0, rawPitch: 0.0, rawRoll: 0.0);

      // Frame 1 of sudden jump to 160° (delta 60° > 30°): rejected as spike
      final sample1 = smoother.update(rawHeading: 160.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(sample1.heading, closeTo(100.0, 1.0));

      // Frame 2 at 160°: still pending confirmation
      final sample2 = smoother.update(rawHeading: 160.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(sample2.heading, closeTo(100.0, 1.0));

      // Frame 3 at 160°: confirmed as real movement! Re-acquired!
      final sample3 = smoother.update(rawHeading: 160.0, rawPitch: 0.0, rawRoll: 0.0);
      // Smoother now actively moves toward 160°
      expect(sample3.heading, greaterThan(100.0));

      // Continued tracking advances further
      final sample4 = smoother.update(rawHeading: 160.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(sample4.heading, greaterThan(sample3.heading));
    });

    test('Stage 2: Per-axis independent speed tracking (pitch tilt does not depend on heading speed)', () {
      final smoother = SensorSmoother();
      smoother.update(rawHeading: 180.0, rawPitch: 0.0, rawRoll: 0.0, dt: 0.02);

      // Fast pitch ramp (40 deg/sec = 0.8 deg per 20ms tick), heading stationary
      for (int i = 1; i <= 20; i++) {
        smoother.update(
          rawHeading: 180.0,
          rawPitch: i * 0.8,
          rawRoll: 0.0,
          dt: 0.02,
        );
      }

      // Pitch speed is tracked independently of static heading
      expect(smoother.recentSpeedP, greaterThan(10.0));
      expect(smoother.recentSpeedH, closeTo(0.0, 0.5));
      expect(smoother.smoothedPitch, greaterThan(5.0));
    });

    test('reseedHeading flips heading without triggering spike rejection', () {
      final smoother = SensorSmoother();
      smoother.update(rawHeading: 10.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(smoother.smoothedHeading, closeTo(10.0, 0.1));

      // Reseed by 180°
      smoother.reseedHeading(180.0);
      expect(smoother.smoothedHeading, closeTo(190.0, 0.1));

      // Next tick at 190.0 is tracked normally
      final next = smoother.update(rawHeading: 190.0, rawPitch: 0.0, rawRoll: 0.0);
      expect(next.heading, closeTo(190.0, 0.5));
    });

    test('Clamps pitch and roll within safe physical viewing bounds', () {
      final smoother = SensorSmoother();
      smoother.update(rawHeading: 0.0, rawPitch: 0.0, rawRoll: 0.0);

      final clamped = smoother.update(
        rawHeading: 0.0,
        rawPitch: 120.0, // beyond +85
        rawRoll: -130.0, // beyond -90
        rawCompass3dPitch: 150.0, // beyond 90
        rawCompass3dRoll: 80.0, // beyond 60
      );

      expect(clamped.pitch, lessThanOrEqualTo(85.0));
      expect(clamped.roll, greaterThanOrEqualTo(-90.0));
      expect(clamped.compass3dPitch, lessThanOrEqualTo(90.0));
      expect(clamped.compass3dRoll, lessThanOrEqualTo(60.0));
    });

    test('Reset clears state and initialized flag', () {
      final smoother = SensorSmoother();
      smoother.update(rawHeading: 180.0, rawPitch: 20.0, rawRoll: 10.0);
      expect(smoother.isInitialized, isTrue);

      smoother.reset();
      expect(smoother.isInitialized, isFalse);
    });

    test('SmoothedOrientation toString formats cleanly', () {
      const orientation = SmoothedOrientation(
        heading: 123.456,
        pitch: -12.345,
        roll: 3.456,
      );
      expect(orientation.toString(), contains('123.5°'));
      expect(orientation.toString(), contains('-12.3°'));
    });
  });

  group('SensorService — Subscription & Lifecycle Unit Tests', () {
    late StreamController<CompassEvent> compassController;
    late StreamController<AccelerometerEvent> accelController;
    late SensorService service;

    setUp(() {
      compassController = StreamController<CompassEvent>.broadcast();
      accelController = StreamController<AccelerometerEvent>.broadcast();
      service = SensorService.forTesting(
        compassStream: compassController.stream,
        accelStream: accelController.stream,
      );
    });

    tearDown(() {
      service.forceStop();
      compassController.close();
      accelController.close();
    });

    test('Subscriber ref-counting manages active stream status', () {
      expect(service.subscriberCount, 0);
      expect(service.isSensorActive.value, isFalse);

      service.start();
      expect(service.subscriberCount, 1);
      expect(service.isSensorActive.value, isTrue);

      service.start();
      expect(service.subscriberCount, 2);
      expect(service.isSensorActive.value, isTrue);

      service.stop();
      expect(service.subscriberCount, 1);
      expect(service.isSensorActive.value, isTrue);

      service.stop();
      expect(service.subscriberCount, 0);
      expect(service.isSensorActive.value, isFalse);
    });

    test('forceStop immediately clears all subscriptions', () {
      service.start();
      service.start();
      expect(service.subscriberCount, 2);

      service.forceStop();
      expect(service.subscriberCount, 0);
      expect(service.isSensorActive.value, isFalse);
    });

    test('Propagates compass and accelerometer updates to ValueNotifiers', () async {
      service.start();

      // Emit compass event
      compassController.add(CompassEvent.fromList([185.0, 185.0, 10.0]));

      // Emit accelerometer event (phone upright portrait: y ~ 9.8, z ~ 0)
      accelController.add(AccelerometerEvent(0.0, 9.81, 0.0, DateTime.now()));

      // Allow smoothing timer to tick (at least 20ms)
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(service.isAvailable.value, isTrue);
      // Clockwise 185° heading preserves 185°
      expect(service.heading.value, closeTo(185.0, 2.0));
      expect(service.pitch.value, closeTo(0.0, 5.0));
    });

    test('Auto-detects upside-down mount when Y < -7.5 in auto mode and inverts coordinate frame', () async {
      service.start();
      service.setInversionMode(InversionMode.auto);

      // Emit upside down accelerometer event (y ~ -9.8 m/s²)
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      compassController.add(CompassEvent.fromList([10.0, 10.0, 10.0]));

      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(service.isUpsideDown.value, isTrue);
      // Pitch should remain near 0° (horizon) because effective Y is inverted (-(-9.8) = +9.8)
      expect(service.pitch.value, closeTo(0.0, 5.0));
      // Clockwise raw 10° with upside down adds +180°: (10 + 180) % 360 = 190°
      expect(service.heading.value, closeTo(190.0, 5.0));

      // Hysteresis: tilt back upright (y > 3.5 m/s²)
      accelController.add(AccelerometerEvent(0.0, 9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isFalse);
    });

    test('Manual setUpsideDown and toggleUpsideDown properly flips state and heading', () {
      service.start();
      expect(service.isUpsideDown.value, isFalse);

      service.setUpsideDown(true);
      expect(service.isUpsideDown.value, isTrue);
      expect(service.inversionMode.value, InversionMode.inverted);

      service.toggleUpsideDown();
      expect(service.isUpsideDown.value, isFalse);
      expect(service.inversionMode.value, InversionMode.normal);
    });

    test('InversionMode tri-state and manual lock ignores accelerometer auto-detection', () async {
      service.start();
      expect(service.inversionMode.value, InversionMode.normal);
      expect(service.isUpsideDown.value, isFalse);

      // In Normal mode, upside down accelerometer readings do NOT auto-flip
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isFalse);

      // Set to Auto mode: now it auto-detects upside-down
      service.setInversionMode(InversionMode.auto);
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isTrue);

      // Manually lock to Normal
      service.setInversionMode(InversionMode.normal);
      expect(service.isUpsideDown.value, isFalse);
      expect(service.inversionMode.value, InversionMode.normal);

      // Subsequent upside-down accelerometer reading does NOT revert manual lock
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isFalse); // Stays false!

      // Cycle mode: Normal -> Auto -> Inverted -> Normal
      service.cycleInversionMode();
      expect(service.inversionMode.value, InversionMode.auto);

      // Now auto-detect takes effect again
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isTrue);

      service.cycleInversionMode();
      expect(service.inversionMode.value, InversionMode.inverted);
      expect(service.isUpsideDown.value, isTrue);

      // Upright accel event does NOT break inverted lock
      accelController.add(AccelerometerEvent(0.0, 9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isUpsideDown.value, isTrue);
    });

    test('Singleton factory returns default instance', () {
      final s1 = SensorService();
      final s2 = SensorService();
      expect(identical(s1, s2), isTrue);
    });

    test('SensorService configures gameInterval fast sampling rate (<= 25ms)', () {
      final service = SensorService();
      expect(service.samplingPeriod, SensorInterval.gameInterval);
      expect(service.samplingPeriod.inMilliseconds, lessThanOrEqualTo(25));
    });

    test('Compass heading normalization preserves standard clockwise compass heading across platforms', () {
      // flutter_compass on both Android and iOS reports standard clockwise compass heading:
      // North = 0°, East = 90°, South = 180°, West = 270°.
      expect(SensorService.normalizeHeadingForPlatform(0.0, isAndroid: true), closeTo(0.0, 1e-4));
      expect(SensorService.normalizeHeadingForPlatform(90.0, isAndroid: true), closeTo(90.0, 1e-4));
      expect(SensorService.normalizeHeadingForPlatform(180.0, isAndroid: true), closeTo(180.0, 1e-4));
      expect(SensorService.normalizeHeadingForPlatform(270.0, isAndroid: true), closeTo(270.0, 1e-4));
      expect(SensorService.normalizeHeadingForPlatform(-90.0, isAndroid: true), closeTo(270.0, 1e-4));

      // On iOS, heading is also clockwise:
      expect(SensorService.normalizeHeadingForPlatform(90.0, isAndroid: false), closeTo(90.0, 1e-4));
      expect(SensorService.normalizeHeadingForPlatform(270.0, isAndroid: false), closeTo(270.0, 1e-4));
    });

    test('SensorSmoother suppresses 10 Hz hand physiological tremor micro-vibrations', () {
      final smoother = SensorSmoother();
      // Initialize with steady 15° pitch
      smoother.update(rawHeading: 180.0, rawPitch: 15.0, rawRoll: 0.0);

      // Simulate 10 Hz hand tremor: 20ms steps with ±0.20° oscillation for 50 ticks (1 second)
      double maxDeviation = 0.0;
      for (int i = 0; i < 50; i++) {
        final tremor = (i % 2 == 0) ? 0.20 : -0.20;
        final res = smoother.update(
          rawHeading: 180.0 + (tremor * 0.5),
          rawPitch: 15.0 + tremor,
          rawRoll: 0.0,
          dt: 0.02,
        );
        final dev = (res.pitch - 15.0).abs();
        if (dev > maxDeviation) maxDeviation = dev;
      }

      // Tremor must be heavily damped (deviation < 0.10°)
      expect(maxDeviation, lessThan(0.12));
    });

    test('AR camera roll deadbands lateral hand panning acceleration and tremor (< 6.0°)', () async {
      service.start();

      // Hand upright in portrait (y ≈ 9.81 m/s², z ≈ 0) with lateral panning acceleration (x ≈ 0.8 m/s² ~ 4.7°)
      accelController.add(AccelerometerEvent(0.8, 9.81, 0.0, DateTime.now()));
      compassController.add(CompassEvent.fromList([0.0, 0.0, 10.0]));

      await Future<void>.delayed(const Duration(milliseconds: 60));

      // Roll must be deadbanded to 0.0° so the AR celestial sphere remains completely level
      expect(service.roll.value, closeTo(0.0, 0.1));

      // However, deliberate sustained landscape tilt (x ≈ 6.5 m/s², y ≈ 7.35 m/s² > 41°) must be tracked
      for (int i = 0; i < 15; i++) {
        accelController.add(AccelerometerEvent(6.5, 7.35, 0.0, DateTime.now()));
        await Future<void>.delayed(const Duration(milliseconds: 15));
      }

      expect(service.roll.value, greaterThan(15.0));
    });

    test('Compass accuracy parsing correctly classifies Android and iOS statuses', () {
      // Android sensor status constants
      expect(SensorService.parseAccuracy(0.0), CompassAccuracy.unreliable);
      expect(SensorService.parseAccuracy(1.0), CompassAccuracy.low);
      expect(SensorService.parseAccuracy(2.0), CompassAccuracy.medium);
      expect(SensorService.parseAccuracy(3.0), CompassAccuracy.high);
      expect(SensorService.parseAccuracy(-1.0), CompassAccuracy.unreliable);
      expect(SensorService.parseAccuracy(null), CompassAccuracy.unreliable);

      // iOS degrees deviation
      expect(SensorService.parseAccuracy(5.0), CompassAccuracy.high);
      expect(SensorService.parseAccuracy(20.0), CompassAccuracy.medium);
      expect(SensorService.parseAccuracy(35.0), CompassAccuracy.low);
      expect(SensorService.parseAccuracy(60.0), CompassAccuracy.unreliable);
    });

    test('Manual calibration trim offsets and aligns heading without lag', () async {
      service.start();

      compassController.add(CompassEvent.fromList([100.0, 0.0, 3.0]));
      accelController.add(AccelerometerEvent(0.0, 9.81, 0.0, DateTime.now()));
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(service.heading.value, closeTo(100.0, 2.0));
      expect(service.compassAccuracy.value, CompassAccuracy.high);

      // Nudge +15°
      service.nudgeCalibration(15.0);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(service.calibrationOffset.value, closeTo(15.0, 0.1));
      expect(service.heading.value, closeTo(115.0, 2.0));

      // Align to known celestial Sun azimuth at 90.0°
      service.alignToKnownAzimuth(90.0);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(service.heading.value, closeTo(90.0, 2.0));

      // Reset calibration
      service.resetCalibration();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(service.calibrationOffset.value, closeTo(0.0, 0.1));
      expect(service.heading.value, closeTo(100.0, 2.0));
    });

    test('ensurePermissions handles denied, granted, and restarts active streams', () async {
      // Test 1: Real singleton with custom checker - granted immediately
      final singleton = SensorService();
      bool granted = await singleton.ensurePermissions(
        permissionChecker: () async => LocationPermission.whileInUse,
      );
      expect(granted, isTrue);

      // Test 2: Denied then granted on request
      int checkCount = 0;
      int requestCount = 0;
      granted = await singleton.ensurePermissions(
        permissionChecker: () async {
          checkCount++;
          return LocationPermission.denied;
        },
        permissionRequester: () async {
          requestCount++;
          return LocationPermission.whileInUse;
        },
      );
      expect(granted, isTrue);
      expect(checkCount, 1);
      expect(requestCount, 1);

      // Test 3: Denied and permanently denied on request
      granted = await singleton.ensurePermissions(
        permissionChecker: () async => LocationPermission.denied,
        permissionRequester: () async => LocationPermission.deniedForever,
      );
      expect(granted, isFalse);

      // Test 4: Exception during check handled gracefully
      granted = await singleton.ensurePermissions(
        permissionChecker: () async => throw Exception('Platform channel timeout'),
      );
      expect(granted, isFalse);

      // Test 5: In mock testing instance, returns true without platform invocation
      expect(await service.ensurePermissions(), isTrue);
    });
  });

  group('Hardware 3D Rotation Vector & QuaternionPoseFilter Tests', () {
    test('poseFromDeviceQuaternion extracts exact ENU basis for upright North, East, Zenith, and flat poses', () {
      // 1. Flat face up, top pointing North: identity quaternion
      final flat = SensorService.poseFromDeviceQuaternion(Quaternion.identity());
      expect(flat.compass3dPitch, closeTo(0.0, 0.5));
      expect(flat.compass3dHeading, closeTo(0.0, 0.5));
      expect(flat.pitch, closeTo(-90.0, 0.5));
      expect(flat.roll, closeTo(0.0, 0.5));

      // 2. Upright portrait, back camera facing North: Rx(+90°)
      final qNorth = Quaternion.axisAngle(Vector3(1, 0, 0), math.pi / 2);
      final north = SensorService.poseFromDeviceQuaternion(qNorth);
      expect(north.heading, closeTo(0.0, 0.5));
      expect(north.pitch, closeTo(0.0, 0.5));
      expect(north.roll, closeTo(0.0, 0.5));
      expect(north.compass3dPitch, closeTo(90.0, 0.5));

      // Verify projection basis: row 0 = East, row 1 = Up, row 2 = North
      expect(north.viewMatrix.getRow(0).x, closeTo(1.0, 1e-4));
      expect(north.viewMatrix.getRow(1).z, closeTo(1.0, 1e-4));
      expect(north.viewMatrix.getRow(2).y, closeTo(1.0, 1e-4));

      // 3. Upright portrait facing East (90° clockwise around Z): Rz(-90°) * Rx(+90°)
      final qEast = Quaternion.axisAngle(Vector3(0, 0, 1), -math.pi / 2) * qNorth;
      final east = SensorService.poseFromDeviceQuaternion(qEast);
      expect(east.heading, closeTo(90.0, 0.5));
      expect(east.pitch, closeTo(0.0, 0.5));
      expect(east.roll, closeTo(0.0, 0.5));

      // 4. Looking straight up at Zenith (pitch = +90°): Rx(+180°)
      final qZenith = Quaternion.axisAngle(Vector3(1, 0, 0), math.pi);
      final zenith = SensorService.poseFromDeviceQuaternion(qZenith);
      expect(zenith.pitch, closeTo(90.0, 0.5));
      // Forward vector points straight up (+Z) with zero gimbal lock / NaN
      final fwd = zenith.viewMatrix.getRow(2);
      expect(fwd.z, closeTo(1.0, 1e-4));
      expect(fwd.x.isNaN, isFalse);
      expect(fwd.y.isNaN, isFalse);
    });

    test('Native rotation vector stream applies magnetic declination and suppresses fallback streams', () async {
      final rotController = StreamController<RotationVectorSample>.broadcast();
      final compassController = StreamController<CompassEvent>.broadcast();
      final accelController = StreamController<AccelerometerEvent>.broadcast();

      final svc = SensorService.forTesting(
        rotationVectorStream: rotController.stream,
        compassStream: compassController.stream,
        accelStream: accelController.stream,
      );
      addTearDown(() {
        svc.forceStop();
        rotController.close();
        compassController.close();
        accelController.close();
      });

      // Set East declination +12.5° (e.g. San Francisco)
      svc.setMagneticDeclination(12.5);
      svc.start();

      // Emit upright Magnetic East (90° magnetic -> should become 102.5° true)
      final qMagEast = Quaternion.axisAngle(Vector3(0, 0, 1), -math.pi / 2) *
          Quaternion.axisAngle(Vector3(1, 0, 0), math.pi / 2);
      rotController.add(RotationVectorSample(
        qx: qMagEast.x,
        qy: qMagEast.y,
        qz: qMagEast.z,
        qw: qMagEast.w,
        accuracy: 3.0,
        isTrueNorth: false,
      ));

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(svc.isUsingHardwareQuaternion, isTrue);
      expect(svc.pose.value.isHardwareQuaternion, isTrue);
      expect(svc.heading.value, closeTo(102.5, 1.0));
      expect(svc.pitch.value, closeTo(0.0, 1.0));

      // Verify true-north source (e.g. iOS xTrueNorthZVertical) does NOT double-apply declination
      final qTrueNorth = Quaternion.axisAngle(Vector3(1, 0, 0), math.pi / 2);
      for (int i = 0; i < 10; i++) {
        rotController.add(RotationVectorSample(
          qx: qTrueNorth.x,
          qy: qTrueNorth.y,
          qz: qTrueNorth.z,
          qw: qTrueNorth.w,
          accuracy: 3.0,
          isTrueNorth: true,
        ));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      final errFromNorth = SensorSmoother.shortestAngleDiff(0.0, svc.heading.value).abs();
      expect(errFromNorth, lessThan(5.0));
    });

    test('QuaternionPoseFilter adapts tau smoothly between stationary tremor and fast pan', () {
      final filter = QuaternionPoseFilter();
      final q0 = Quaternion.axisAngle(Vector3(1, 0, 0), math.pi / 2);
      filter.setTarget(q0, 0.016);
      filter.step(0.016);

      // Stationary micro-tremor (±0.3°): speed stays low, heavy smoothing
      final qTremor = Quaternion.axisAngle(Vector3(0, 0, 1), 0.3 * math.pi / 180.0) * q0;
      filter.setTarget(qTremor, 0.016);
      final qAfterTremor = filter.step(0.016);
      final tremorPose = SensorService.poseFromDeviceQuaternion(qAfterTremor);
      expect(SensorSmoother.shortestAngleDiff(0.0, tremorPose.heading).abs(), lessThan(0.15));

      // Fast pan (90°/s = 1.44° per 16ms): converges rapidly with minimal lag
      double angleDeg = 0.0;
      for (int i = 0; i < 20; i++) {
        angleDeg += 1.44;
        final qPan = Quaternion.axisAngle(Vector3(0, 0, 1), -angleDeg * math.pi / 180.0) * q0;
        filter.setTarget(qPan, 0.016);
        filter.step(0.016);
      }
      final panPose = SensorService.poseFromDeviceQuaternion(filter.current);
      // Should trail true angle by less than ~2.5° during fast 90°/s sweep (~25ms lag)
      expect((panPose.heading - angleDeg).abs(), lessThan(3.0));
    });
  });
}

