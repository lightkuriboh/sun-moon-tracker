import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/celestial_dial_view.dart';

void main() {
  testWidgets('CelestialDialView renders 2D dial, legend, and custom painter', (WidgetTester tester) async {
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

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CelestialDialView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: [],
          ),
        ),
      ),
    );

    // Verify title and legend text
    expect(find.text('Overhead 360° Celestial Compass Dial'), findsOneWidget);
    expect(find.text('Sun Arc'), findsOneWidget);
    expect(find.text('Moon Arc'), findsOneWidget);
    expect(find.text('North (0°)'), findsOneWidget);

    // Verify CustomPaint
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('CelestialDialView respects showSun: false and showMoon: false', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 60.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 90.0, altitude: 30.0, distance: 384400.0, isAboveHorizon: true);

    // Test with Sun disabled
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CelestialDialView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: [],
            moonTrajectory: [],
            showSun: false,
            showMoon: true,
          ),
        ),
      ),
    );

    expect(find.byType(CustomPaint), findsWidgets);

    // Test with Moon disabled
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CelestialDialView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: [],
            moonTrajectory: [],
            showSun: true,
            showMoon: false,
          ),
        ),
      ),
    );

    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('CelestialDialView renders Moon trajectory and below-horizon celestial bodies', (WidgetTester tester) async {
    const sunPosBelow = CelestialPosition(azimuth: 240.0, altitude: -15.0, distance: 1.0, isAboveHorizon: false);
    const moonPosBelow = CelestialPosition(azimuth: 60.0, altitude: -20.0, distance: 384400.0, isAboveHorizon: false);

    const sunTrajWithBelow = [
      TrajectoryPointData(hour: 5, minute: 0, timeStr: "05:00", azimuth: 80, altitude: -5, isAboveHorizon: false),
      TrajectoryPointData(hour: 6, minute: 0, timeStr: "06:00", azimuth: 90, altitude: 2, isAboveHorizon: true),
      TrajectoryPointData(hour: 7, minute: 0, timeStr: "07:00", azimuth: 100, altitude: 15, isAboveHorizon: true),
      TrajectoryPointData(hour: 19, minute: 0, timeStr: "19:00", azimuth: 275, altitude: -2, isAboveHorizon: false),
    ];

    const moonTraj = [
      TrajectoryPointData(hour: 18, minute: 0, timeStr: "18:00", azimuth: 100, altitude: 5, isAboveHorizon: true),
      TrajectoryPointData(hour: 22, minute: 0, timeStr: "22:00", azimuth: 160, altitude: 45, isAboveHorizon: true),
      TrajectoryPointData(hour: 4, minute: 0, timeStr: "04:00", azimuth: 260, altitude: -10, isAboveHorizon: false),
    ];

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CelestialDialView(
            sunPosition: sunPosBelow,
            moonPosition: moonPosBelow,
            sunTrajectory: sunTrajWithBelow,
            moonTrajectory: moonTraj,
            showSun: true,
            showMoon: true,
          ),
        ),
      ),
    );

    expect(find.byType(CustomPaint), findsWidgets);
  });
}
