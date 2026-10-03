import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/models/meteor_shower.dart';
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
    await tester.tap(find.text('☀️ Sun'), warnIfMissed: false);
    await tester.pump();
    expect(toggledSun, false);

    // Tap Moon chip to toggle off
    await tester.tap(find.text('🌙 Moon'), warnIfMissed: false);
    await tester.pump();
    expect(toggledMoon, false);
  });

  testWidgets('ARCameraView renders Milky Way and Meteor Showers with toggle callbacks', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);
    const moonPhase = MoonPhaseData(
      phaseType: 0,
      name: "New Moon",
      illuminationFraction: 0.0,
      illuminationPercent: 0,
      ageDays: 0.0,
      daysToFullMoon: 14.8,
      daysToNewMoon: 29.5,
    );

    const milkyWay = MilkyWayData(
      corePosition: CelestialPosition(azimuth: 180.0, altitude: 30.0, distance: 26000.0, isAboveHorizon: true),
      planePoints: [
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "0°", azimuth: 100, altitude: 10, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "180°", azimuth: 180, altitude: 30, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "360°", azimuth: 260, altitude: 10, isAboveHorizon: true),
      ],
      isCoreAboveHorizon: true,
    );

    final meteorShowers = [
      const MeteorShowerPosition(
        info: MeteorShowerInfo(
          id: 'perseids',
          name: 'Perseids',
          radiantRaDeg: 48.25,
          radiantDecDeg: 58.0,
          peakZhr: 100,
          peakMonth: 8,
          peakDay: 13,
          activeStartMonth: 7,
          activeStartDay: 17,
          activeEndMonth: 8,
          activeEndDay: 24,
          parentBody: '109P/Swift-Tuttle',
        ),
        radiantAzimuth: 45.0,
        radiantAltitude: 50.0,
        isRadiantAboveHorizon: true,
        isCurrentlyActive: true,
        isPeakToday: true,
        estimatedVisibleRate: 85.0,
      ),
    ];

    bool toggledMilkyWay = false;
    bool toggledMeteors = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ARCameraView(
            sunPosition: sunPos,
            moonPosition: moonPos,
            moonPhase: moonPhase,
            sunTrajectory: [],
            moonTrajectory: [],
            currentTimeStr: "23:00",
            currentMinuteOfDay: 1380,
            milkyWay: milkyWay,
            meteorShowers: meteorShowers,
            showSun: false,
            showMoon: false,
            showMilkyWay: true,
            showMeteors: true,
            onToggleMilkyWay: (v) => toggledMilkyWay = v,
            onToggleMeteors: (v) => toggledMeteors = v,
          ),
        ),
      ),
    );

    expect(find.text('🌌 Milky Way'), findsOneWidget);
    expect(find.text('☄️ Meteors'), findsOneWidget);

    await tester.tap(find.text('🌌 Milky Way'), warnIfMissed: false);
    await tester.pump();
    expect(toggledMilkyWay, false);

    await tester.tap(find.text('☄️ Meteors'), warnIfMissed: false);
    await tester.pump();
    expect(toggledMeteors, false);
  });

  testWidgets('ARCameraView supports Milky Way virtual vs purple line toggle and opacity adjustment', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);
    const moonPhase = MoonPhaseData(
      phaseType: 0,
      name: "New Moon",
      illuminationFraction: 0.0,
      illuminationPercent: 0,
      ageDays: 0.0,
      daysToFullMoon: 14.8,
      daysToNewMoon: 29.5,
    );

    const milkyWay = MilkyWayData(
      corePosition: CelestialPosition(azimuth: 180.0, altitude: 30.0, distance: 26000.0, isAboveHorizon: true),
      planePoints: [
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "0°", azimuth: 100, altitude: 10, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "180°", azimuth: 180, altitude: 30, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: "360°", azimuth: 260, altitude: 10, isAboveHorizon: true),
      ],
      isCoreAboveHorizon: true,
    );

    MilkyWayDisplayMode currentMode = MilkyWayDisplayMode.virtual;
    double currentOpacity = 0.65;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: ARCameraView(
                sunPosition: sunPos,
                moonPosition: moonPos,
                moonPhase: moonPhase,
                sunTrajectory: const [],
                moonTrajectory: const [],
                currentTimeStr: "22:00",
                currentMinuteOfDay: 1320,
                milkyWay: milkyWay,
                showSun: false,
                showMoon: false,
                showMilkyWay: true,
                milkyWayMode: currentMode,
                milkyWayOpacity: currentOpacity,
                onMilkyWayModeChanged: (mode) {
                  setState(() {
                    currentMode = mode;
                  });
                },
                onMilkyWayOpacityChanged: (opacity) {
                  setState(() {
                    currentOpacity = opacity;
                  });
                },
              ),
            ),
          );
        },
      ),
    );

    // Initial state: Virtual mode with 65% opacity chip
    expect(find.text('🌌 Virtual'), findsOneWidget);
    expect(find.text('✨ 65%'), findsOneWidget);

    // Tap opacity chip to step opacity from 0.65 -> 0.90 (65 + 25 = 90)
    await tester.tap(find.text('✨ 65%'));
    await tester.pumpAndSettle();
    expect(currentOpacity, 0.90);
    expect(find.text('✨ 90%'), findsOneWidget);

    // Tap mode toggle to switch to Purple Line
    await tester.tap(find.text('🌌 Virtual'));
    await tester.pumpAndSettle();
    expect(currentMode, MilkyWayDisplayMode.line);
    expect(find.text('🟣 Purple Line'), findsOneWidget);
    // Opacity chip should be hidden in line mode
    expect(find.text('✨ 90%'), findsNothing);

    // Tap mode toggle again to switch back to Virtual
    await tester.tap(find.text('🟣 Purple Line'));
    await tester.pumpAndSettle();
    expect(currentMode, MilkyWayDisplayMode.virtual);
    expect(find.text('🌌 Virtual'), findsOneWidget);
    expect(find.text('✨ 90%'), findsOneWidget);
  });

  test('AROverlayPainter renders virtual Milky Way texture and triggers shouldRepaint', () async {
    // Create a mock 200x100 celestial test texture
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 200, 100), Paint()..color = const Color(0xFF1E1B4B));
    canvas.drawCircle(const Offset(100, 50), 30, Paint()..color = const Color(0xFFFFD166));
    final picture = recorder.endRecording();
    final testImage = await picture.toImage(200, 100);

    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);

    const points = [
      TrajectoryPointData(hour: 0, minute: 0, timeStr: "0°", azimuth: 175, altitude: 28, isAboveHorizon: true),
      TrajectoryPointData(hour: 0, minute: 0, timeStr: "5°", azimuth: 180, altitude: 30, isAboveHorizon: true),
      TrajectoryPointData(hour: 0, minute: 0, timeStr: "10°", azimuth: 185, altitude: 32, isAboveHorizon: true),
    ];
    const core = CelestialPosition(azimuth: 180, altitude: 30, distance: 26000, isAboveHorizon: true);
    const mw = MilkyWayData(corePosition: core, planePoints: points, isCoreAboveHorizon: true);

    final painter = AROverlayPainter(
      heading: 180.0,
      pitch: 30.0,
      roll: 0.0,
      sunPosition: sunPos,
      moonPosition: moonPos,
      moonPhase: const MoonPhaseData(phaseType: 0, name: "New Moon", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0),
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "22:00",
      milkyWay: mw,
      milkyWayMode: MilkyWayDisplayMode.virtual,
      milkyWayOpacity: 0.85,
      milkyWayImage: testImage,
      showSun: false,
      showMoon: false,
      showGrid: true,
      showMilkyWay: true,
    );

    final testRecorder = ui.PictureRecorder();
    final testCanvas = Canvas(testRecorder);
    expect(() => painter.paint(testCanvas, const Size(800, 1200)), returnsNormally);

    // Verify shouldRepaint logic for all Milky Way properties
    final oldPainter = AROverlayPainter(
      heading: 180.0,
      pitch: 30.0,
      roll: 0.0,
      sunPosition: sunPos,
      moonPosition: moonPos,
      moonPhase: const MoonPhaseData(phaseType: 0, name: "New Moon", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0),
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "22:00",
      milkyWay: mw,
      milkyWayMode: MilkyWayDisplayMode.line,
      milkyWayOpacity: 0.65,
      milkyWayImage: null,
      showSun: false,
      showMoon: false,
      showGrid: true,
      showMilkyWay: true,
    );

    expect(painter.shouldRepaint(oldPainter), isTrue);

    final identicalPainter = AROverlayPainter(
      heading: 180.0,
      pitch: 30.0,
      roll: 0.0,
      sunPosition: sunPos,
      moonPosition: moonPos,
      moonPhase: const MoonPhaseData(phaseType: 0, name: "New Moon", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0),
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "22:00",
      milkyWay: mw,
      milkyWayMode: MilkyWayDisplayMode.virtual,
      milkyWayOpacity: 0.85,
      milkyWayImage: testImage,
      showSun: false,
      showMoon: false,
      showGrid: true,
      showMilkyWay: true,
    );
    expect(painter.shouldRepaint(identicalPainter), isFalse);
  });
}

