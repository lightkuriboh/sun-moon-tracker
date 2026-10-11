import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/ar_camera_view.dart';
import 'package:vector_math/vector_math_64.dart';

void main() {
  const dummySun = CelestialPosition(azimuth: 180, altitude: 0, distance: 1, isAboveHorizon: true);
  const dummyMoon = CelestialPosition(azimuth: 0, altitude: 0, distance: 384400, isAboveHorizon: false);
  const dummyPhase = MoonPhaseData(phaseType: 0, name: "New", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0);

  AROverlayPainter createPainter({double heading = 0.0, double pitch = 0.0, double roll = 0.0}) {
    return AROverlayPainter(
      heading: heading,
      pitch: pitch,
      roll: roll,
      sunPosition: dummySun,
      moonPosition: dummyMoon,
      moonPhase: dummyPhase,
      sunTrajectory: const [],
      moonTrajectory: const [],
      currentTimeStr: "12:00",
      showSun: true,
      showMoon: true,
      showGrid: true,
    );
  }

  group('AROverlayPainter batched polyline path clipping tests', () {
    const size = Size(360, 640);
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;

    test('returns null for fewer than 2 points', () {
      final painter = createPainter();
      expect(painter.buildClippedPolylinePath([], size), isNull);
      expect(painter.buildClippedPolylinePath([Vector3(0, 0, 1)], size), isNull);
    });

    test('returns null when all segments are behind near plane', () {
      final painter = createPainter(heading: 0, pitch: 0, roll: 0);
      // Camera faces North (+Y in ENU). Behind camera means Y < nearZ.
      final points = [
        Vector3(0, -1.0, 0), // South
        Vector3(1, -2.0, 0), // South-East
        Vector3(-1, -1.5, 0), // South-West
      ];
      final path = painter.buildClippedPolylinePath(points, size, nearZ: 0.1);
      expect(path, isNull);
    });

    test('generates connected path for points in front of camera', () {
      final painter = createPainter(heading: 0, pitch: 0, roll: 0);
      // North is forward (Y > 0 in ENU), East is right (X > 0), Up is Z > 0
      final points = [
        Vector3(0, 1.0, 0), // Direct center
        Vector3(0.2, 1.0, 0), // Slightly to the right
      ];
      final path = painter.buildClippedPolylinePath(points, size, nearZ: 0.1);
      expect(path, isNotNull);
      final bounds = path!.getBounds();
      // First point should project to screen center (cx, cy)
      expect(bounds.left, closeTo(cx, 1.0));
      expect(bounds.top, closeTo(cy, 1.0));
      expect(bounds.right, greaterThan(cx));
    });

    test('analytically clips segment entering visible half-space', () {
      final painter = createPainter(heading: 0, pitch: 0, roll: 0);
      // Segment starts behind camera (Y = -1.0) and ends in front (Y = 1.0)
      // Crossing Y = nearZ = 0.1 occurs at t = (0.1 - (-1.0)) / (1.0 - (-1.0)) = 1.1 / 2.0 = 0.55
      final points = [
        Vector3(0, -1.0, 0),
        Vector3(0, 1.0, 0),
      ];
      final path = painter.buildClippedPolylinePath(points, size, nearZ: 0.1);
      expect(path, isNotNull);
      final bounds = path!.getBounds();
      // Since X=0 and Z=0, both the clipped point (Y=0.1) and end point (Y=1.0) project to (cx, cy)
      expect(bounds.left, closeTo(cx, 0.5));
      expect(bounds.right, closeTo(cx, 0.5));
      expect(bounds.top, closeTo(cy, 0.5));
      expect(bounds.bottom, closeTo(cy, 0.5));
    });

    test('analytically clips segment exiting visible half-space', () {
      final painter = createPainter(heading: 0, pitch: 0, roll: 0);
      // Starts in front (Y = 1.0, X = 0.2) and exits to behind (Y = -1.0, X = 0.1)
      final points = [
        Vector3(0.2, 1.0, 0),
        Vector3(0.1, -1.0, 0),
      ];
      final path = painter.buildClippedPolylinePath(points, size, nearZ: 0.1);
      expect(path, isNotNull);
      final bounds = path!.getBounds();
      expect(bounds.width, greaterThan(0));
    });

    test('handles multi-segment loop entering and exiting near plane', () {
      final painter = createPainter(heading: 0, pitch: 0, roll: 0);
      // Simulate an orbit: behind -> in front -> behind
      final points = [
        Vector3(0, -2.0, 0),
        Vector3(-1.0, 0.0, 0),
        Vector3(0, 1.0, 0),
        Vector3(1.0, 0.0, 0),
        Vector3(0, -2.0, 0),
      ];
      final path = painter.buildClippedPolylinePath(points, size, nearZ: 0.1);
      expect(path, isNotNull);
      final bounds = path!.getBounds();
      expect(bounds.width, greaterThan(0));
    });
  });
}
