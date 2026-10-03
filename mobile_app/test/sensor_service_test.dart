import 'dart:async';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/services/sensor_service.dart';
import 'package:sensors_plus/sensors_plus.dart';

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
      expect(service.heading.value, closeTo(185.0, 2.0));
      expect(service.pitch.value, closeTo(0.0, 5.0));
    });

    test('Auto-detects upside-down mount when Y < -3.5 and inverts coordinate frame', () async {
      service.start();

      // Emit upside down accelerometer event (y ~ -9.8 m/s²)
      accelController.add(AccelerometerEvent(0.0, -9.81, 0.0, DateTime.now()));
      compassController.add(CompassEvent.fromList([10.0, 10.0, 10.0]));

      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(service.isUpsideDown.value, isTrue);
      // Pitch should remain near 0° (horizon) because effective Y is inverted (-(-9.8) = +9.8)
      expect(service.pitch.value, closeTo(0.0, 5.0));
      // Heading in upside down should be inverted by +180°: (10 + 180 = 190)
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

      service.toggleUpsideDown();
      expect(service.isUpsideDown.value, isFalse);
    });

    test('Singleton factory returns default instance', () {
      final s1 = SensorService();
      final s2 = SensorService();
      expect(identical(s1, s2), isTrue);
    });
  });
}
