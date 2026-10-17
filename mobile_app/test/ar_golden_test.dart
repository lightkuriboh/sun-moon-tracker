import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/views/ar_camera_view.dart';

void main() {
  const dummySun = CelestialPosition(azimuth: 180, altitude: 0, distance: 1, isAboveHorizon: true);
  const dummyMoon = CelestialPosition(azimuth: 0, altitude: 0, distance: 384400, isAboveHorizon: false);
  const dummyPhase = MoonPhaseData(phaseType: 0, name: "New", illuminationFraction: 0, illuminationPercent: 0, ageDays: 0, daysToFullMoon: 14, daysToNewMoon: 0);

  AROverlayPainter createPainter({double heading = 0.0, double pitch = 0.0, double roll = 0.0, double fovH = 65.0}) {
    return AROverlayPainter(
      heading: heading,
      pitch: pitch,
      roll: roll,
      fovH: fovH,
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

  group('AR Golden Vectors Cross-Platform Parity Tests (Mobile/Flutter)', () {
    late Map<String, dynamic> goldenData;

    setUpAll(() {
      // Locate shared/ar_golden/ar_golden_vectors.json relative to repository root
      var file = File('../shared/ar_golden/ar_golden_vectors.json');
      if (!file.existsSync()) {
        file = File('shared/ar_golden/ar_golden_vectors.json');
      }
      expect(file.existsSync(), isTrue, reason: 'Golden vectors file must exist');
      goldenData = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    });

    test('Declination correction matches canonical golden test vectors (E3)', () {
      final declinationCases = goldenData['declination_cases'] as List<dynamic>;
      for (final raw in declinationCases) {
        final tc = raw as Map<String, dynamic>;
        final magHeading = (tc['mag_heading'] as num).toDouble();
        final declination = (tc['declination'] as num).toDouble();
        final expectedTrue = (tc['expected_true_heading'] as num).toDouble();

        final calculatedTrue = (magHeading + declination + 360.0) % 360.0;
        expect(calculatedTrue, closeTo(expectedTrue, 1e-6), reason: tc['id'] as String);
      }
    });

    test('Pinhole perspective projection matches canonical golden vectors (P1 - P5)', () {
      final camera = goldenData['camera'] as Map<String, dynamic>;
      final width = (camera['width'] as num).toDouble();
      final height = (camera['height'] as num).toDouble();
      final size = Size(width, height);

      final projectionCases = goldenData['projection_cases'] as List<dynamic>;
      for (final raw in projectionCases) {
        final tc = raw as Map<String, dynamic>;
        final id = tc['id'] as String;
        final camH = (tc['camera_heading'] as num).toDouble();
        final camP = (tc['camera_pitch'] as num).toDouble();
        final camR = (tc['camera_roll'] as num).toDouble();
        final objAz = (tc['object_azimuth'] as num).toDouble();
        final objAlt = (tc['object_altitude'] as num).toDouble();
        final visible = tc['visible'] as bool;

        final painter = createPainter(heading: camH, pitch: camP, roll: camR);
        final projected = painter.projectForTest(objAz, objAlt, size);

        if (!visible) {
          expect(projected, isNull, reason: '$id should be clipped / behind camera');
        } else {
          expect(projected, isNotNull, reason: '$id should be visible');
          final expectedU = (tc['expected_u'] as num).toDouble();
          final expectedV = (tc['expected_v'] as num).toDouble();

          expect(projected!.dx, closeTo(expectedU, 0.1), reason: '$id pixel u');
          expect(projected.dy, closeTo(expectedV, 0.1), reason: '$id pixel v');
        }
      }
    });
  });
}
