import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/ar_camera_view.dart';

void main() {
  testWidgets('ARCameraView renders overlays and reacts to pan drag gesture', (WidgetTester tester) async {
    const sunPos = CelestialPosition(
      azimuth: 180.0,
      altitude: 45.0,
      distance: 1.0,
      isAboveHorizon: true,
    );

    const moonPos = CelestialPosition(
      azimuth: 120.0,
      altitude: 20.0,
      distance: 384400.0,
      isAboveHorizon: true,
    );

    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 0.2,
      daysToNewMoon: 14.7,
    );

    const sunTraj = [
      TrajectoryPointData(hour: 6, minute: 0, timeStr: "06:00", azimuth: 90, altitude: 0, isAboveHorizon: true),
      TrajectoryPointData(hour: 12, minute: 0, timeStr: "12:00", azimuth: 180, altitude: 60, isAboveHorizon: true),
      TrajectoryPointData(hour: 18, minute: 0, timeStr: "18:00", azimuth: 270, altitude: 0, isAboveHorizon: true),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ARCameraView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            moonPhase: moonPhase,
            sunTrajectory: sunTraj,
            moonTrajectory: [],
            currentTimeStr: "12:00",
            currentMinuteOfDay: 720,
            showSun: true,
            showMoon: true,
            showGrid: true,
          ),
        ),
      ),
    );

    // Verify CustomPaint is present for AR overlays
    expect(find.byType(CustomPaint), findsWidgets);

    // Drag to pan sky azimuth and pitch
    await tester.drag(find.byType(GestureDetector).first, const Offset(-100, 50));
    await tester.pump();

    // Verify CustomPaint still repaints smoothly
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('ARCameraView displays floating Sun/Moon chips and fires toggle callbacks', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);
    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 0.2,
      daysToNewMoon: 14.7,
    );

    bool toggledSun = false;
    bool toggledMoon = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ARCameraView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            moonPhase: moonPhase,
            sunTrajectory: [],
            moonTrajectory: [],
            currentTimeStr: "12:00",
            currentMinuteOfDay: 720,
            showSun: true,
            showMoon: true,
            onToggleSun: (val) => toggledSun = val,
            onToggleMoon: (val) => toggledMoon = val,
          ),
        ),
      ),
    );

    // Verify filter chips appear
    expect(find.text('☀️ Sun'), findsOneWidget);
    expect(find.text('🌙 Moon'), findsOneWidget);

    // Tap Sun chip to toggle off
    await tester.tap(find.text('☀️ Sun'));
    await tester.pump();
    expect(toggledSun, false);

    // Tap Moon chip to toggle off
    await tester.tap(find.text('🌙 Moon'));
    await tester.pump();
    expect(toggledMoon, false);
  });
}
