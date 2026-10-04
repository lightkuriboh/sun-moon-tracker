import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/compass_3d_view.dart';
import 'package:mobile_app/views/ar_camera_view.dart';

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

  testWidgets('Compass3DView renders 3D sphere, controls, and data cards', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Compass3DView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            showSun: true,
            showMoon: true,
          ),
        ),
      ),
    );

    // Verify title and legend
    expect(find.text('3D Celestial Compass Sphere'), findsOneWidget);
    expect(find.text('Sun Arc & Line'), findsOneWidget);
    expect(find.text('Moon Arc & Line'), findsOneWidget);
    expect(find.text('North (0°)'), findsOneWidget);

    // Verify control action buttons
    expect(find.text('Live Sensors'), findsOneWidget);
    expect(find.text('Snap Flat'), findsOneWidget);

    // Verify Sun and Moon position cards
    expect(find.text('☀️ Sun'), findsOneWidget);
    expect(find.text('🌙 Moon'), findsOneWidget);

    // Verify Compass3DSphere custom paint widget
    expect(find.byType(Compass3DSphere), findsOneWidget);
  });

  testWidgets('Compass3DView respects showSun: false and showMoon: false', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Compass3DView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            showSun: false,
            showMoon: true,
          ),
        ),
      ),
    );

    expect(find.text('☀️ Sun'), findsNothing);
    expect(find.text('🌙 Moon'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Compass3DView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            showSun: true,
            showMoon: false,
          ),
        ),
      ),
    );

    expect(find.text('☀️ Sun'), findsOneWidget);
    expect(find.text('🌙 Moon'), findsNothing);
  });

  testWidgets('Compass3DView responds to pan drag and snap flat button', (WidgetTester tester) async {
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

    // Drag the 3D sphere canvas
    final sphereFinder = find.byType(Compass3DSphere);
    expect(sphereFinder, findsOneWidget);

    await tester.drag(sphereFinder, const Offset(-50, 40));
    await tester.pump();

    // Verify that mode shifted to manual/tilted
    expect(find.text('Manual Drag'), findsOneWidget);

    // Tap "Snap Flat"
    await tester.tap(find.text('Snap Flat'));
    await tester.pump();

    expect(find.text('Flat Top-Down Compass Face (Phone Flat Face Up)'), findsOneWidget);
  });

  testWidgets('ARCameraView includes 3D compass overlay and toggle chip', (WidgetTester tester) async {
    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 29.5,
      daysToNewMoon: 14.8,
    );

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

    // Verify 3D Compass toggle chip exists in AR HUD
    expect(find.text('🧭 3D Compass'), findsOneWidget);

    // Verify floating 3D Compass sphere is rendered in AR view
    expect(find.byType(Compass3DSphere), findsOneWidget);

    // Toggle 3D compass off
    await tester.tap(find.text('🧭 3D Compass'));
    await tester.pump();

    // 3D Compass overlay should now be hidden
    expect(find.byType(Compass3DSphere), findsNothing);

    // Toggle back on
    await tester.tap(find.text('🧭 3D Compass'));
    await tester.pump();
    expect(find.byType(Compass3DSphere), findsOneWidget);
  });

  testWidgets('Compass3DView and ARCameraView support Milky Way display and toggles', (WidgetTester tester) async {
    const mwCore = CelestialPosition(
      azimuth: 245.0,
      altitude: 42.0,
      distance: 26000.0,
      isAboveHorizon: true,
    );
    const mw = MilkyWayData(
      corePosition: mwCore,
      planePoints: [
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "0°", azimuth: 245, altitude: 42, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "90°", azimuth: 335, altitude: 15, isAboveHorizon: true),
      ],
      isCoreAboveHorizon: true,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Compass3DView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            milkyWay: mw,
            showSun: true,
            showMoon: true,
            showMilkyWay: true,
          ),
        ),
      ),
    );

    // Verify Milky Way card and legend
    expect(find.text('🌌 MW Core'), findsOneWidget);
    expect(find.text('Milky Way'), findsOneWidget);

    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 29.5,
      daysToNewMoon: 14.8,
    );

    // Test in ARCameraView
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ARCameraView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            moonPhase: moonPhase,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            milkyWay: mw,
            currentTimeStr: "23:00",
            showMilkyWay: true,
          ),
        ),
      ),
    );

    expect(find.text('🌌 Milky Way'), findsOneWidget);
  });

  testWidgets('Compass3DView and ARCameraView support constellation rendering and picker triggers', (WidgetTester tester) async {
    const testConstellation = ConstellationData(
      id: 'orion',
      name: 'Orion',
      englishName: 'The Hunter',
      category: 'Equatorial',
      description: 'Iconic constellation with Betelgeuse & Rigel',
      stars: [
        ConstellationStar(name: 'Betelgeuse', azimuth: 120, altitude: 35, magnitude: 0.5, isAboveHorizon: true),
        ConstellationStar(name: 'Rigel', azimuth: 110, altitude: 25, magnitude: 0.1, isAboveHorizon: true),
      ],
      lines: [
        [0, 1],
      ],
      centerAzimuth: 115,
      centerAltitude: 30,
      isAnyStarAboveHorizon: true,
    );

    bool openedPicker = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Compass3DView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            constellations: const [testConstellation],
            showConstellations: true,
            onOpenConstellations: () {
              openedPicker = true;
            },
          ),
        ),
      ),
    );

    // Verify constellations button and legend
    expect(find.text('✨ Stars (1)'), findsOneWidget);
    expect(find.text('Constellations'), findsOneWidget);

    // Tap button to verify callback
    await tester.tap(find.text('✨ Stars (1)'));
    await tester.pump();
    expect(openedPicker, isTrue);

    // Verify in ARCameraView
    bool arOpenedPicker = false;
    bool toggledStars = false;

    const moonPhase = MoonPhaseData(
      phaseType: 4,
      name: "Full Moon",
      illuminationFraction: 0.99,
      illuminationPercent: 99,
      ageDays: 14.8,
      daysToFullMoon: 29.5,
      daysToNewMoon: 14.8,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ARCameraView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            moonPhase: moonPhase,
            sunTrajectory: sunTraj,
            moonTrajectory: moonTraj,
            currentTimeStr: "21:00",
            constellations: const [testConstellation],
            showConstellations: true,
            onToggleConstellations: (val) {
              toggledStars = true;
            },
            onOpenConstellationPicker: () {
              arOpenedPicker = true;
            },
          ),
        ),
      ),
    );

    expect(find.text('✨ Stars'), findsOneWidget);
    expect(find.text('Pick'), findsOneWidget);

    // Tap Stars chip
    await tester.tap(find.text('✨ Stars'));
    await tester.pump();
    expect(toggledStars, isTrue);

    // Tap Pick button
    await tester.tap(find.text('Pick'));
    await tester.pump();
    expect(arOpenedPicker, isTrue);
  });

  testWidgets('Compass3DSphere renders without inversion at zenith and upright angles', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            height: 300,
            child: Compass3DSphere(
              sunPosition: sunPos,
              moonPosition: moonPos,
              sunTrajectory: sunTraj,
              moonTrajectory: moonTraj,
              heading: 0.0,
              pitch: 90.0, // Upright: Zenith top, Nadir bottom
            ),
          ),
        ),
      ),
    );

    expect(find.byType(Compass3DSphere), findsOneWidget);
  });
}

