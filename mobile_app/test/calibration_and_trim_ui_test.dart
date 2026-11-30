import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/services/sensor_service.dart';
import 'package:mobile_app/views/ar_camera_view.dart';
import 'package:mobile_app/views/compass_3d_view.dart';

void main() {
  const sunPos = CelestialPosition(
    azimuth: 180.0,
    altitude: 60.0,
    distance: 1.0,
    isAboveHorizon: true,
  );

  const moonPos = CelestialPosition(
    azimuth: 90.0,
    altitude: 30.0,
    distance: 384400.0,
    isAboveHorizon: true,
  );

  const sunTraj = [
    TrajectoryPointData(hour: 6, minute: 0, timeStr: "06:00", azimuth: 90, altitude: 0, isAboveHorizon: true),
    TrajectoryPointData(hour: 12, minute: 0, timeStr: "12:00", azimuth: 180, altitude: 60, isAboveHorizon: true),
    TrajectoryPointData(hour: 18, minute: 0, timeStr: "18:00", azimuth: 270, altitude: 0, isAboveHorizon: true),
  ];

  const moonTraj = [
    TrajectoryPointData(hour: 18, minute: 0, timeStr: "18:00", azimuth: 90, altitude: 10, isAboveHorizon: true),
    TrajectoryPointData(hour: 23, minute: 0, timeStr: "23:00", azimuth: 180, altitude: 45, isAboveHorizon: true),
  ];

  const moonPhase = MoonPhaseData(
    phaseType: 4,
    name: "Full Moon",
    illuminationFraction: 0.99,
    illuminationPercent: 99,
    ageDays: 14.8,
    daysToFullMoon: 29.5,
    daysToNewMoon: 14.8,
  );

  setUp(() {
    SensorService().resetCalibration();
    SensorService().compassAccuracy.value = CompassAccuracy.high;
  });

  group('Compass3DView - Accuracy Warning Badge and Calibration Modal', () {
    testWidgets('Shows unreliable warning badge and opens Figure-8 modal', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SensorService().compassAccuracy.value = CompassAccuracy.unreliable;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Compass3DView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
            ),
          ),
        ),
      );

      // Warning badge should be visible
      final badgeFinder = find.text('Compass Uncalibrated • Tap to Wave ∞');
      expect(badgeFinder, findsOneWidget);

      // Tap badge to open calibration modal
      await tester.tap(badgeFinder);
      await tester.pumpAndSettle();

      // Verify modal content
      expect(find.text('Compass Sensor Calibration'), findsOneWidget);
      expect(find.text('Wave phone in a Figure-8 (∞) pattern'), findsOneWidget);
      expect(find.text('Sensor Status: Unreliable (Wave phone in figure-8)'), findsOneWidget);

      // Change accuracy to low and medium while modal is open
      SensorService().compassAccuracy.value = CompassAccuracy.low;
      await tester.pump();
      expect(find.text('Sensor Status: Low Accuracy (Needs calibration)'), findsOneWidget);

      SensorService().compassAccuracy.value = CompassAccuracy.medium;
      await tester.pump();
      expect(find.text('Sensor Status: Medium Accuracy'), findsOneWidget);

      SensorService().compassAccuracy.value = CompassAccuracy.high;
      await tester.pump();
      expect(find.text('Sensor Status: High Accuracy (Calibrated)'), findsOneWidget);

      // Close modal with Done button
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsNothing);
    });

    testWidgets('Shows low accuracy badge and closes modal via close icon', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SensorService().compassAccuracy.value = CompassAccuracy.low;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Compass3DView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
            ),
          ),
        ),
      );

      final badgeFinder = find.text('Low Compass Accuracy • Tap to Wave ∞');
      expect(badgeFinder, findsOneWidget);

      await tester.tap(badgeFinder);
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsOneWidget);

      // Tap close icon button
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsNothing);
    });
  });

  group('Compass3DView - Trim Sheet, Align to Sun, and Nudges', () {
    testWidgets('Opens Trim sheet and triggers Align to Sun, nudges, and reset', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Compass3DView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
            ),
          ),
        ),
      );

      // Initially Trim button has label "Trim"
      expect(find.text('Trim'), findsOneWidget);

      // Tap Trim button
      await tester.tap(find.text('Trim'));
      await tester.pumpAndSettle();

      expect(find.text('Compass Heading Trim'), findsOneWidget);
      expect(find.text('Current Offset: 0.0°'), findsOneWidget);

      // Tap Align to Sun button
      final alignBtn = find.text('Align Current Heading to Sun (180°)');
      expect(alignBtn, findsOneWidget);
      await tester.tap(alignBtn);
      await tester.pump();

      // Tap nudge buttons
      await tester.tap(find.text('+5°'));
      await tester.pump();
      await tester.tap(find.text('+1°'));
      await tester.pump();
      await tester.tap(find.text('-1°'));
      await tester.pump();
      await tester.tap(find.text('-5°'));
      await tester.pump();

      // Tap Reset
      await tester.tap(find.text('Reset'));
      await tester.pump();

      expect(SensorService().calibrationOffset.value, closeTo(0.0, 1e-4));

      // Close trim sheet
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text('Compass Heading Trim'), findsNothing);
    });

    testWidgets('Trim button shows active offset when non-zero', (WidgetTester tester) async {
      SensorService().setCalibrationOffset(8.0);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Compass3DView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
            ),
          ),
        ),
      );

      expect(find.text('Trim: +8°'), findsOneWidget);
    });
  });

  group('ARCameraView - Accuracy Warning Badge, Calibration Modal, and Lifecycle', () {
    testWidgets('Shows accuracy badges (unreliable & low) and opens calibration modal', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SensorService().compassAccuracy.value = CompassAccuracy.unreliable;

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ARCameraView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              moonPhase: moonPhase,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
              currentTimeStr: "12:00",
              currentMinuteOfDay: 720,
            ),
          ),
        ),
      );

      final unreliableBadge = find.text('Uncalibrated • Wave ∞');
      expect(unreliableBadge, findsOneWidget);

      await tester.tap(unreliableBadge);
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsOneWidget);
      expect(find.text('Sensor Status: Unreliable (Wave phone in figure-8)'), findsOneWidget);

      // Test status transitions in AR modal
      SensorService().compassAccuracy.value = CompassAccuracy.low;
      await tester.pump();
      expect(find.text('Sensor Status: Low Accuracy (Needs calibration)'), findsOneWidget);

      SensorService().compassAccuracy.value = CompassAccuracy.medium;
      await tester.pump();
      expect(find.text('Sensor Status: Medium Accuracy'), findsOneWidget);

      SensorService().compassAccuracy.value = CompassAccuracy.high;
      await tester.pump();
      expect(find.text('Sensor Status: High Accuracy (Calibrated)'), findsOneWidget);

      // Close modal
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsNothing);

      // Test low accuracy badge
      SensorService().compassAccuracy.value = CompassAccuracy.low;
      await tester.pump();

      final lowBadge = find.text('Low Accuracy • Wave ∞');
      expect(lowBadge, findsOneWidget);

      await tester.tap(lowBadge);
      await tester.pumpAndSettle();
      expect(find.text('Compass Sensor Calibration'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Compass Sensor Calibration'), findsNothing);
    });

    testWidgets('Responds to AppLifecycleState paused and resumed', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ARCameraView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              moonPhase: moonPhase,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
              currentTimeStr: "12:00",
              currentMinuteOfDay: 720,
              isActive: true,
            ),
          ),
        ),
      );

      // Trigger pause, inactive, detached, and resumed
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(find.byType(ARCameraView), findsOneWidget);
    });
  });

  group('ARCameraView - Trim Panel, Align to Sun, Nudges, and Figure-8 Help', () {
    testWidgets('Toggles trim panel, triggers Align to Sun with SnackBar, and nudges', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ARCameraView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              moonPhase: moonPhase,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
              currentTimeStr: "12:00",
              currentMinuteOfDay: 720,
            ),
          ),
        ),
      );

      // Initially trim panel is hidden
      expect(find.textContaining('🎯 Align to Sun'), findsNothing);

      // Find and tap Trim icon button to reveal trim panel
      final trimIconFinder = find.byIcon(Icons.tune);
      expect(trimIconFinder, findsOneWidget);
      await tester.tap(trimIconFinder);
      await tester.pump();

      // Trim panel should now be visible
      final alignToSunFinder = find.text('🎯 Align to Sun (180°)');
      expect(alignToSunFinder, findsOneWidget);

      // Tap Align to Sun
      await tester.tap(alignToSunFinder);
      await tester.pump();

      // Verify SnackBar appears
      expect(find.text('Aligned heading to Sun azimuth (180°)'), findsOneWidget);

      // Tap nudge buttons in AR view
      await tester.tap(find.text('+5°'));
      await tester.pump();
      await tester.tap(find.text('+1°'));
      await tester.pump();
      await tester.tap(find.text('-1°'));
      await tester.pump();
      await tester.tap(find.text('-5°'));
      await tester.pump();

      // Tap reset button '0°'
      await tester.tap(find.text('0°'));
      await tester.pump();
      expect(SensorService().calibrationOffset.value, closeTo(0.0, 1e-4));

      // Tap Figure-8 help icon
      final helpIcon = find.byIcon(Icons.help_outline);
      expect(helpIcon, findsOneWidget);
      await tester.tap(helpIcon);
      await tester.pumpAndSettle();

      expect(find.text('Compass Sensor Calibration'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Toggle trim panel closed by tapping the tune icon again
      await tester.tap(trimIconFinder);
      await tester.pump();
      expect(find.textContaining('🎯 Align to Sun'), findsNothing);
    });

    testWidgets('AR Camera trim panel displays Lens FOV slider defaulting to 60° (Natural)', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ARCameraView(
              sunPosition: sunPos,
              moonPosition: moonPos,
              moonPhase: moonPhase,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
              currentTimeStr: "12:00",
              currentMinuteOfDay: 720,
            ),
          ),
        ),
      );

      // Open trim panel
      final trimIconFinder = find.byIcon(Icons.tune);
      await tester.tap(trimIconFinder);
      await tester.pump();

      // Verify natural Lens FOV is displayed with 60° and "Natural" badge by default
      expect(find.text('Lens FOV: 60°'), findsOneWidget);
      expect(find.text('Natural'), findsOneWidget);

      // Locate Slider and drag to adjust FOV
      final sliderFinder = find.byType(Slider);
      expect(sliderFinder, findsOneWidget);
      await tester.drag(sliderFinder, const Offset(-50, 0));
      await tester.pump();

      // Verify FOV value changed
      expect(find.text('Lens FOV: 60°'), findsNothing);
      expect(find.textContaining('Lens FOV:'), findsOneWidget);
    });
  });
}
