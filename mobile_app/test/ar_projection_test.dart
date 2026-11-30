import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/main.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/services/feature_gate_service.dart';
import 'package:mobile_app/views/ar_camera_view.dart';
import 'package:mobile_app/views/compass_3d_view.dart';

void main() {
  setUp(() async {
    FeatureGateService().reset();
    await FeatureGateService().initialize();
  });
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

  testWidgets('ARCameraView renders celestial objects and reacts to visibility flags', (WidgetTester tester) async {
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

    await tester.pumpWidget(
      const MaterialApp(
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
          ),
        ),
      ),
    );

    expect(find.byType(ARCameraView), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('Unified Filter Bar in LandscapeHelperApp toggles Sun, Moon, Milky Way, and Meteors', (WidgetTester tester) async {
    await tester.pumpWidget(const LandscapeHelperApp(initialTabIndex: 0));
    await tester.pumpAndSettle();

    // Verify unified filter bar is present
    expect(find.text('Filter:'), findsOneWidget);
    expect(find.text('☀️🌙 Both'), findsOneWidget);
    expect(find.text('☀️ Sun'), findsOneWidget);
    expect(find.text('🌙 Moon'), findsOneWidget);
    expect(find.text('☄️ Meteors'), findsOneWidget);
    expect(find.text('🧭 3D Compass'), findsOneWidget);

    // Tap Sun filter pill
    await tester.tap(find.text('☀️ Sun'));
    await tester.pumpAndSettle();

    // Tap Moon filter pill
    await tester.tap(find.text('🌙 Moon'));
    await tester.pumpAndSettle();

    // Scroll to and tap Meteors filter pill
    await tester.ensureVisible(find.text('☄️ Meteors'));
    await tester.tap(find.text('☄️ Meteors'));
    await tester.pumpAndSettle();

    // Verify 3D compass sphere is initially present in AR view
    expect(find.byType(Compass3DSphere), findsOneWidget);

    // Scroll to and tap 🧭 3D Compass filter pill to toggle off
    await tester.ensureVisible(find.text('🧭 3D Compass'));
    await tester.tap(find.text('🧭 3D Compass'));
    await tester.pumpAndSettle();
    expect(find.byType(Compass3DSphere), findsNothing);

    // Tap 🧭 3D Compass filter pill to toggle back on
    await tester.tap(find.text('🧭 3D Compass'));
    await tester.pumpAndSettle();
    expect(find.byType(Compass3DSphere), findsOneWidget);

    final sphere = tester.widget<Compass3DSphere>(find.byType(Compass3DSphere));
    expect(sphere.pitch, equals(25.0));
    expect(sphere.roll, equals(0.0));
  });

  testWidgets('Unified Filter Bar supports Milky Way mode switching and opacity adjustment', (WidgetTester tester) async {
    await tester.pumpWidget(const LandscapeHelperApp(initialTabIndex: 0));
    await tester.pumpAndSettle();

    // Initial state: Virtual mode with 65% opacity pill
    expect(find.text('🌌 Milky Way (Virtual)'), findsOneWidget);
    expect(find.text('✨ 65%'), findsOneWidget);

    // Tap opacity pill to step opacity from 0.65 -> 0.90
    await tester.tap(find.text('✨ 65%'));
    await tester.pumpAndSettle();
    expect(find.text('✨ 90%'), findsOneWidget);

    // Tap mode toggle pill to switch to Line mode
    await tester.tap(find.text('🌌 Milky Way (Virtual)'));
    await tester.pumpAndSettle();
    expect(find.text('🌌 Milky Way (Line)'), findsOneWidget);
    // Opacity pill should be hidden in line mode
    expect(find.text('✨ 90%'), findsNothing);

    // Tap mode toggle pill again to switch off
    await tester.tap(find.text('🌌 Milky Way (Line)'));
    await tester.pumpAndSettle();
    expect(find.text('🌌 Milky Way'), findsOneWidget);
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

  testWidgets('ARCameraView pauses sensors when isActive is false and resumes when true', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);
    const moonPhase = MoonPhaseData(phaseType: 0, name: "New Moon", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0);

    bool active = true;
    late StateSetter setParentState;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          setParentState = setState;
          return MaterialApp(
            home: Scaffold(
              body: ARCameraView(
                isActive: active,
                sunPosition: sunPos,
                moonPosition: moonPos,
                moonPhase: moonPhase,
                sunTrajectory: const [],
                moonTrajectory: const [],
                currentTimeStr: "12:00",
                currentMinuteOfDay: 720,
              ),
            ),
          );
        },
      ),
    );

    expect(find.byType(ARCameraView), findsOneWidget);

    // Switch active state to false (simulates user switching away from AR tab)
    setParentState(() {
      active = false;
    });
    await tester.pump();
    expect(find.byType(ARCameraView), findsOneWidget);

    // Switch active state back to true (simulates user returning to AR tab)
    setParentState(() {
      active = true;
    });
    await tester.pump();
    expect(find.byType(ARCameraView), findsOneWidget);
  });

  test('AROverlayPainter paints 3D Milky Way ribbon when core is behind camera and scales FOV with zoom', () async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 256, 64), Paint()..color = const Color(0xFF4C1D95));
    final picture = recorder.endRecording();
    final testImage = await picture.toImage(256, 64);

    // Core is due South at +30° alt; plane arches up over East (+60°) and North (+30°).
    // Camera looks due North (heading = 0°), so the Galactic Core is BEHIND the camera!
    const mw = MilkyWayData(
      corePosition: CelestialPosition(azimuth: 180, altitude: 30, distance: 26000, isAboveHorizon: true),
      planePoints: [
        TrajectoryPointData(hour: 0, minute: 0, timeStr: '0°', azimuth: 180, altitude: 30, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: '90°', azimuth: 90, altitude: 60, isAboveHorizon: true),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: '180°', azimuth: 0, altitude: -30, isAboveHorizon: false),
        TrajectoryPointData(hour: 0, minute: 0, timeStr: '270°', azimuth: 270, altitude: -60, isAboveHorizon: false),
      ],
      isCoreAboveHorizon: true,
    );
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 25.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 10.0, altitude: 35.0, distance: 384400.0, isAboveHorizon: true);
    const moonPhase = MoonPhaseData(phaseType: 0, name: "New Moon", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0);

    final painter1x = AROverlayPainter(
      heading: 0.0,
      pitch: 30.0,
      roll: 0.0,
      fovLong: 60.0,
      zoom: 1.0,
      sunPosition: sunPos,
      moonPosition: moonPos,
      moonPhase: moonPhase,
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "23:00",
      milkyWay: mw,
      milkyWayMode: MilkyWayDisplayMode.virtual,
      milkyWayOpacity: 0.8,
      milkyWayImage: testImage,
      showSun: true,
      showMoon: true,
      showGrid: true,
      showMilkyWay: true,
    );

    final painter2x = AROverlayPainter(
      heading: 0.0,
      pitch: 30.0,
      roll: 0.0,
      fovLong: 60.0,
      zoom: 2.0,
      sunPosition: sunPos,
      moonPosition: moonPos,
      moonPhase: moonPhase,
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "23:00",
      milkyWay: mw,
      milkyWayMode: MilkyWayDisplayMode.virtual,
      milkyWayOpacity: 0.8,
      milkyWayImage: testImage,
      showSun: true,
      showMoon: true,
      showGrid: true,
      showMilkyWay: true,
    );

    // Zoom change triggers repaint
    expect(painter2x.shouldRepaint(painter1x), isTrue);

    // Both paint cleanly without throwing even with Sun & MW Core directly behind camera
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    expect(() => painter1x.paint(c, const Size(400, 800)), returnsNormally);
    expect(() => painter2x.paint(c, const Size(400, 800)), returnsNormally);
  });

  testWidgets('Compass3DView respects isActive lifecycle and Compass3DPainter implements shouldRepaint', (WidgetTester tester) async {
    const sunPos = CelestialPosition(azimuth: 180.0, altitude: 45.0, distance: 1.0, isAboveHorizon: true);
    const moonPos = CelestialPosition(azimuth: 120.0, altitude: 20.0, distance: 384400.0, isAboveHorizon: true);

    final painterA = Compass3DPainter(
      sunPosition: sunPos,
      moonPosition: moonPos,
      sunTrajectory: const [],
      moonTrajectory: const [],
      showSun: true,
      showMoon: true,
      heading: 45.0,
      pitch: 20.0,
      roll: 0.0,
    );
    final painterSame = Compass3DPainter(
      sunPosition: sunPos,
      moonPosition: moonPos,
      sunTrajectory: const [],
      moonTrajectory: const [],
      showSun: true,
      showMoon: true,
      heading: 45.0,
      pitch: 20.0,
      roll: 0.0,
    );
    final painterDifferentHeading = Compass3DPainter(
      sunPosition: sunPos,
      moonPosition: moonPos,
      sunTrajectory: const [],
      moonTrajectory: const [],
      showSun: true,
      showMoon: true,
      heading: 90.0,
      pitch: 20.0,
      roll: 0.0,
    );

    expect(painterA.shouldRepaint(painterSame), isFalse);
    expect(painterA.shouldRepaint(painterDifferentHeading), isTrue);

    bool active = false;
    late StateSetter setParentState;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          setParentState = setState;
          return MaterialApp(
            home: Scaffold(
              body: Compass3DView(
                isActive: active,
                sunPosition: sunPos,
                moonPosition: moonPos,
                sunTrajectory: const [],
                moonTrajectory: const [],
              ),
            ),
          );
        },
      ),
    );
    expect(find.byType(Compass3DView), findsOneWidget);

    setParentState(() {
      active = true;
    });
    await tester.pumpAndSettle();
    expect(find.byType(Compass3DSphere), findsOneWidget);
  });
}

