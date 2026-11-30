import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' hide Colors;
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/services/sensor_service.dart';
import 'package:mobile_app/services/sky_sphere_service.dart';
import 'package:mobile_app/views/ar_camera_view.dart';

void main() {
  group('SkySphereService 3D Geometry Tests', () {
    test('sphericalToENU converts cardinal directions and zenith accurately', () {
      // 1. Zenith: Az = 0°, Alt = 90° -> [0, 0, 1]
      final vZenith = SkySphereService.sphericalToENU(0.0, 90.0);
      expect(vZenith.x.abs(), lessThan(1e-5));
      expect(vZenith.y.abs(), lessThan(1e-5));
      expect((vZenith.z - 1.0).abs(), lessThan(1e-5));

      // 2. North Horizon: Az = 0°, Alt = 0° -> [0, 1, 0]
      final vNorth = SkySphereService.sphericalToENU(0.0, 0.0);
      expect(vNorth.x.abs(), lessThan(1e-5));
      expect((vNorth.y - 1.0).abs(), lessThan(1e-5));
      expect(vNorth.z.abs(), lessThan(1e-5));

      // 3. East Horizon: Az = 90°, Alt = 0° -> [1, 0, 0]
      final vEast = SkySphereService.sphericalToENU(90.0, 0.0);
      expect((vEast.x - 1.0).abs(), lessThan(1e-5));
      expect(vEast.y.abs(), lessThan(1e-5));
      expect(vEast.z.abs(), lessThan(1e-5));

      // 4. South Horizon: Az = 180°, Alt = 0° -> [0, -1, 0]
      final vSouth = SkySphereService.sphericalToENU(180.0, 0.0);
      expect(vSouth.x.abs(), lessThan(1e-5));
      expect((vSouth.y - (-1.0)).abs(), lessThan(1e-5));
      expect(vSouth.z.abs(), lessThan(1e-5));

      // 5. West Horizon: Az = 270°, Alt = 0° -> [-1, 0, 0]
      final vWest = SkySphereService.sphericalToENU(270.0, 0.0);
      expect((vWest.x - (-1.0)).abs(), lessThan(1e-5));
      expect(vWest.y.abs(), lessThan(1e-5));
      expect(vWest.z.abs(), lessThan(1e-5));
    });

    test('densifies sparse trajectory points into high-density spline on S²', () {
      final service = SkySphereService();

      final rawSun = [
        const TrajectoryPointData(
          hour: 6,
          minute: 0,
          timeStr: "06:00",
          azimuth: 85.0,
          altitude: 0.0,
          isAboveHorizon: true,
        ),
        const TrajectoryPointData(
          hour: 7,
          minute: 0,
          timeStr: "07:00",
          azimuth: 95.0,
          altitude: 12.0,
          isAboveHorizon: true,
        ),
      ];

      service.updateTrajectories(rawSun, [], epochKey: "test_epoch_1");

      expect(service.sunCurve.length, greaterThan(12));
      expect(service.sunHourlyMarkers.length, equals(1)); // Even hour 6
      expect(service.sunHourlyMarkers.first.timeStr, equals("06:00"));

      // Invalidation check
      expect(service.needsUpdate("test_epoch_1"), isFalse);
      expect(service.needsUpdate("test_epoch_2"), isTrue);
    });

    test('builds static horizon and altitude rings', () {
      final service = SkySphereService();
      expect(service.horizonRing.length, greaterThan(150));
      expect(service.altitudeRings.length, equals(7)); // +15, +30, +45, +60, +75, -15, -30
      expect(service.cardinalMarkers.length, equals(8));
      expect(service.compassTicks.length, greaterThan(70));
    });

    test('builds and caches 3D spherical MilkyWayRibbonMesh with smooth horizon fade', () {
      final service = SkySphereService();
      const mw = MilkyWayData(
        corePosition: CelestialPosition(
          azimuth: 180.0,
          altitude: 30.0,
          distance: 26000.0,
          isAboveHorizon: true,
        ),
        planePoints: [
          TrajectoryPointData(hour: 0, minute: 0, timeStr: '0°', azimuth: 180.0, altitude: 30.0, isAboveHorizon: true),
          TrajectoryPointData(hour: 0, minute: 0, timeStr: '90°', azimuth: 90.0, altitude: 20.0, isAboveHorizon: true),
          TrajectoryPointData(hour: 0, minute: 0, timeStr: '180°', azimuth: 0.0, altitude: -30.0, isAboveHorizon: false),
          TrajectoryPointData(hour: 0, minute: 0, timeStr: '270°', azimuth: 270.0, altitude: -20.0, isAboveHorizon: false),
        ],
        isCoreAboveHorizon: true,
      );

      final mesh = service.getMilkyWayMesh(mw);
      expect(mesh.cols, greaterThanOrEqualTo(37));
      expect(mesh.rows, greaterThanOrEqualTo(3));

      // Verify caching returns exact same instance for unchanged MilkyWayData
      expect(identical(mesh, service.getMilkyWayMesh(mw)), isTrue);

      // Verify vertices are unit vectors and horizon fade smoothly attenuates below horizon
      bool sawHighHorizonFade = false;
      bool sawAttenuatedBelowHorizon = false;
      final totalVerts = mesh.cols * mesh.rows;
      for (int i = 0; i < totalVerts; i++) {
        final x = mesh.enuX[i];
        final y = mesh.enuY[i];
        final z = mesh.enuZ[i];
        final norm = x * x + y * y + z * z;
        expect((norm - 1.0).abs(), lessThan(1e-4));
        if (z > 0.25 && mesh.horizonFade[i] > 0.99) sawHighHorizonFade = true;
        if (z < -0.25 && mesh.horizonFade[i] <= 0.15) sawAttenuatedBelowHorizon = true;
      }
      expect(sawHighHorizonFade, isTrue);
      expect(sawAttenuatedBelowHorizon, isTrue);

      // Mid-longitude (u = 0.5) at mid-latitude should match Galactic Core direction
      final coreLon = mesh.cols ~/ 2;
      final midLat = mesh.rows ~/ 2;
      final coreIdx = coreLon * mesh.rows + midLat;
      final expectedCore = SkySphereService.sphericalToENU(180.0, 30.0);
      expect((mesh.enuX[coreIdx] - expectedCore.x).abs(), lessThan(0.02));
      expect((mesh.enuY[coreIdx] - expectedCore.y).abs(), lessThan(0.02));
      expect((mesh.enuZ[coreIdx] - expectedCore.z).abs(), lessThan(0.02));
    });
  });

  group('FrustumClipper3D Tests', () {
    test('clips line segment against camera near plane', () {
      // 1. Both endpoints in front (z >= 0.05)
      final p1 = Vector3(0, 0, 1.0);
      final p2 = Vector3(1, 1, 2.0);
      final res1 = FrustumClipper3D.clipLineSegment(p1, p2, nearZ: 0.05);
      expect(res1, isNotNull);
      expect(res1!.p1.z, equals(1.0));
      expect(res1.p2.z, equals(2.0));

      // 2. Both endpoints behind (z < 0.05)
      final pBack1 = Vector3(0, 0, -1.0);
      final pBack2 = Vector3(1, 1, -0.5);
      final res2 = FrustumClipper3D.clipLineSegment(pBack1, pBack2, nearZ: 0.05);
      expect(res2, isNull);

      // 3. Segment straddling near plane
      final pFront = Vector3(0, 0, 1.0);
      final pBehind = Vector3(2, 0, -1.0);
      final res3 = FrustumClipper3D.clipLineSegment(pFront, pBehind, nearZ: 0.05);
      expect(res3, isNotNull);
      expect(res3!.p1.z, equals(1.0));
      expect((res3.p2.z - 0.05).abs(), lessThan(1e-5));
      expect((res3.p2.x - 0.95).abs(), lessThan(1e-3));
    });
  });

  group('SensorService Orientation Quaternion Tests', () {
    test('computeViewMatrix generates orthogonal matrix without gimbal lock at zenith', () {
      // Looking straight at Zenith: heading 180°, pitch 90°, roll 0°
      final mat = SensorService.computeViewMatrix(180.0, 90.0, 0.0);

      // Zenith point in ENU world
      final vZenith = Vector3(0.0, 0.0, 1.0);

      // Camera coordinates: pCam = mat * vZenith
      final pCam = mat * vZenith;

      // In camera space: optical axis is +Z, so pCam should be (0, 0, 1)
      expect(pCam.x.abs(), lessThan(1e-4));
      expect(pCam.y.abs(), lessThan(1e-4));
      expect((pCam.z - 1.0).abs(), lessThan(1e-4));

      // Verify quaternion conversion is finite and normalized
      final quat = SensorService.computeOrientationQuaternion(180.0, 90.0, 0.0);
      expect(quat.x.isNaN, isFalse);
      expect(quat.y.isNaN, isFalse);
      expect(quat.z.isNaN, isFalse);
      expect(quat.w.isNaN, isFalse);
      expect((quat.length - 1.0).abs(), lessThan(1e-4));
    });
  });

  group('AROverlayPainter Stable Sky Sphere Integration', () {
    testWidgets('paints celestial sphere without throwing exceptions', (tester) async {
      final sunPos = const CelestialPosition(
        azimuth: 180.0,
        altitude: 45.0,
        distance: 1.0,
        isAboveHorizon: true,
      );
      final moonPos = const CelestialPosition(
        azimuth: 240.0,
        altitude: 20.0,
        distance: 1.0,
        isAboveHorizon: true,
      );
      final moonPhase = const MoonPhaseData(
        phaseType: 1,
        name: "Waxing Crescent",
        illuminationFraction: 0.25,
        illuminationPercent: 25,
        ageDays: 3.5,
        daysToFullMoon: 11.0,
        daysToNewMoon: 26.0,
      );

      final sunTraj = [
        const TrajectoryPointData(hour: 6, minute: 0, timeStr: "06:00", azimuth: 80, altitude: 0, isAboveHorizon: true),
        const TrajectoryPointData(hour: 12, minute: 0, timeStr: "12:00", azimuth: 180, altitude: 60, isAboveHorizon: true),
        const TrajectoryPointData(hour: 18, minute: 0, timeStr: "18:00", azimuth: 280, altitude: 0, isAboveHorizon: true),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(400, 800),
              painter: AROverlayPainter(
                heading: 180.0,
                pitch: 45.0,
                roll: 0.0,
                sunPosition: sunPos,
                moonPosition: moonPos,
                moonPhase: moonPhase,
                sunTrajectory: sunTraj,
                moonTrajectory: const [],
                currentTimeStr: "12:00",
                showSun: true,
                showMoon: true,
                showGrid: true,
              ),
            ),
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
    });
  });
}
