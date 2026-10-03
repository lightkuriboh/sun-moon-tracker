import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/field_kit_tools.dart';
import 'package:mobile_app/services/feature_gate_service.dart';
import 'package:mobile_app/views/field_kit_view.dart';

void main() {
  group('Field Kit Math & Optical Calculation Tests', () {
    test('SensorPreset diagonal and CoC calculations', () {
      final ff = SensorPreset.presets.firstWhere((p) => p.name.contains('Full Frame'));
      expect(ff.diagonalMm, closeTo(43.266, 0.01));
      expect(ff.defaultCocMm, closeTo(0.0288, 0.001));

      final apsc = SensorPreset.presets.firstWhere((p) => p.name.contains('Sony'));
      expect(apsc.diagonalMm, closeTo(math.sqrt(23.5 * 23.5 + 15.6 * 15.6), 0.01));
    });

    test('FovCalculator computes exact horizontal, vertical, and diagonal FOV', () {
      // 50mm lens on Full Frame (36x24mm)
      final fov50 = FovCalculator.calculate(
        sensorWidthMm: 36.0,
        sensorHeightMm: 24.0,
        focalLengthMm: 50.0,
      );

      // 2 * atan(36 / 100) * 180 / pi ≈ 39.597°
      expect(fov50.horizontalDeg, closeTo(39.6, 0.1));
      // 2 * atan(24 / 100) * 180 / pi ≈ 26.991°
      expect(fov50.verticalDeg, closeTo(27.0, 0.1));
      // 2 * atan(43.266 / 100) * 180 / pi ≈ 46.793°
      expect(fov50.diagonalDeg, closeTo(46.8, 0.1));

      // Guard on 0 or negative focal length
      final fov0 = FovCalculator.calculate(
        sensorWidthMm: 36.0,
        sensorHeightMm: 24.0,
        focalLengthMm: 0,
      );
      expect(fov0.horizontalDeg, 0.0);
    });

    test('FocusStackCalculator computes hyperfocal distance and step distribution', () {
      final stack = FocusStackCalculator.calculate(
        focalLengthMm: 50.0,
        apertureFNumber: 8.0,
        nearSubjectDistanceMeters: 1.5,
        farSubjectDistanceMeters: 15.0,
        cocMm: 0.0288,
      );

      // HFD = (0.05^2 / (8 * 0.0000288)) + 0.05 ≈ 10.9 m
      expect(stack.hyperfocalDistanceMeters, closeTo(10.9, 0.3));
      expect(stack.nearFocusMeters, lessThan(1.5));
      expect(stack.farFocusMeters, greaterThan(1.5));
      expect(stack.recommendedShotCount, greaterThanOrEqualTo(2));
      expect(stack.shotDistancesMeters.first, closeTo(1.5, 1e-4));
    });

    test('NightExposureCalculator 500 Rule and NPF Rule verification', () {
      // 14mm lens at f/2.8, 4.2 um pixel pitch, Dec = 0°
      final night = NightExposureCalculator.calculate(
        focalLengthMm: 14.0,
        apertureFNumber: 2.8,
        pixelPitchMicrons: 4.2,
        declinationDeg: 0.0,
      );

      // 500 / 14 ≈ 35.7s
      expect(night.rule500Seconds, closeTo(35.71, 0.1));
      // NPF: (35 * 2.8 + 30 * 4.2) / (14 * 1.0) = (98 + 126) / 14 = 224 / 14 = 16.0s
      expect(night.npfRuleSeconds, closeTo(16.0, 0.1));
      expect(night.recommendedShutterSpeed, '16.0s');

      // Guard on 0 focal length
      final night0 = NightExposureCalculator.calculate(
        focalLengthMm: 0.0,
        apertureFNumber: 2.8,
      );
      expect(night0.rule500Seconds, 0.0);
    });

    test('NdFilterCalculator calculates stop multipliers and formatted times', () {
      // Base: 1/250s, 10 stops (ND1000 = 2^10 = 1024)
      final nd10 = NdFilterCalculator.calculate(
        baseShutterSeconds: 1.0 / 250.0,
        totalStops: 10.0,
      );
      // (1/250) * 1024 = 4.096s
      expect(nd10.adjustedSeconds, closeTo(4.096, 0.01));
      expect(nd10.formattedTime, '4.1s');
      expect(nd10.requiresBulbTimer, isFalse);

      // Base: 1/30s, 10 stops => 34.1s (bulb mode required)
      final ndBulb = NdFilterCalculator.calculate(
        baseShutterSeconds: 1.0 / 30.0,
        totalStops: 10.0,
      );
      expect(ndBulb.requiresBulbTimer, isTrue);

      // Sub-second result: 1/1000s + 2 stops = 1/250s
      final ndFast = NdFilterCalculator.calculate(
        baseShutterSeconds: 1.0 / 1000.0,
        totalStops: 2.0,
      );
      expect(ndFast.formattedTime, '1/250s');
    });

    test('ApparentSizeCalculator computes lunar image size on sensor', () {
      final size = ApparentSizeCalculator.calculate(
        focalLengthMm: 200.0,
        sensorHeightMm: 24.0,
        angularDiameterDeg: 0.53,
      );

      // 2 * 200 * tan(0.53° / 2) ≈ 1.85 mm
      expect(size.diameterOnSensorMm, closeTo(1.85, 0.05));
      expect(size.sensorHeightPercent, closeTo(7.7, 0.3));
      expect(size.requiredFocalLengthFor50PercentFrame, closeTo(1297.0, 10.0));
    });

    test('SunTerrainCalculator determines ridgeline obstruction', () {
      final clear = SunTerrainCalculator.calculate(
        sunAltitudeDeg: 25.0,
        terrainHorizonAngleDeg: 15.0,
      );
      expect(clear.isSunObstructed, isFalse);
      expect(clear.clearanceAngleDeg, closeTo(10.0, 1e-4));

      final obstructed = SunTerrainCalculator.calculate(
        sunAltitudeDeg: 10.0,
        terrainHorizonAngleDeg: 15.0,
      );
      expect(obstructed.isSunObstructed, isTrue);
      expect(obstructed.clearanceAngleDeg, closeTo(-5.0, 1e-4));
    });

    test('DistanceBearingCalculator Haversine distance and initial bearing', () {
      // Hanoi (21.0285° N, 105.8542° E) to Ho Chi Minh City (10.8231° N, 106.6297° E)
      final res = DistanceBearingCalculator.calculate(
        lat1: 21.0285,
        lon1: 105.8542,
        lat2: 10.8231,
        lon2: 106.6297,
      );

      // Known great circle distance is ~1138 km
      expect(res.distanceKm, closeTo(1138.0, 15.0));
      expect(res.distanceMiles, closeTo(707.0, 15.0));
      // Heading south (~176°)
      expect(res.initialBearingDeg, closeTo(176.0, 5.0));
      expect(res.cardinalDirection, 'S');

      // Same point distance is 0
      final zero = DistanceBearingCalculator.calculate(
        lat1: 10.0,
        lon1: 20.0,
        lat2: 10.0,
        lon2: 20.0,
      );
      expect(zero.distanceKm, closeTo(0.0, 1e-4));
    });
  });

  group('FieldKitView Widget Tests', () {
    setUp(() {
      FeatureGateService().reset();
      FeatureGateService().initialize(
        source: InMemoryConfigSource({
          'fov_calculator': const FeatureConfig(id: 'fov_calculator', displayNameKey: '', category: 'tools'),
          'focus_stack_calculator': const FeatureConfig(id: 'focus_stack_calculator', displayNameKey: '', category: 'tools'),
          'night_exposure_calculator': const FeatureConfig(id: 'night_exposure_calculator', displayNameKey: '', category: 'tools'),
          'nd_filter_calculator': const FeatureConfig(id: 'nd_filter_calculator', displayNameKey: '', category: 'tools'),
          'apparent_size_calculator': const FeatureConfig(id: 'apparent_size_calculator', displayNameKey: '', category: 'tools'),
          'sun_terrain_calculator': const FeatureConfig(id: 'sun_terrain_calculator', displayNameKey: '', category: 'tools'),
          'distance_bearing_calculator': const FeatureConfig(id: 'distance_bearing_calculator', displayNameKey: '', category: 'tools'),
        }),
      );
    });

    testWidgets('Renders tool cards and navigates into active tool view', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Field Kit Tools'), findsOneWidget);
      expect(find.text('FOV Calculator'), findsOneWidget);
      expect(find.text('Focus Stack Calculator'), findsOneWidget);
      expect(find.text('Night Sky Exposure'), findsOneWidget);

      // Tap FOV Calculator
      await tester.tap(find.text('FOV Calculator'));
      await tester.pumpAndSettle();

      expect(find.text('📐 FOV Calculator'), findsOneWidget);
      expect(find.text('Horizontal FOV'), findsOneWidget);

      // Change focal length slider
      final slider = find.byType(Slider);
      expect(slider, findsOneWidget);
      await tester.drag(slider, const Offset(50, 0));
      await tester.pumpAndSettle();

      // Tap back button
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Focus Stack tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Focus Stack Calculator'));
      await tester.pumpAndSettle();

      expect(find.text('🔍 Focus Stack Calculator'), findsOneWidget);
      expect(find.text('Hyperfocal Distance'), findsOneWidget);
      expect(find.text('Recommended Shots'), findsOneWidget);

      // Drag one of the sliders
      await tester.drag(find.byType(Slider).first, const Offset(30, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Night Sky Exposure tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Night Sky Exposure'));
      await tester.pumpAndSettle();

      expect(find.text('🌟 Night Sky Exposure'), findsOneWidget);
      expect(find.text('NPF Rule (Pinpoint Stars)'), findsOneWidget);
      expect(find.text('500 Rule (Classic)'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(20, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('ND Filter tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('ND Filter Calculator'));
      await tester.pumpAndSettle();

      expect(find.text('🔆 ND Filter Calculator'), findsOneWidget);
      expect(find.text('Adjusted Exposure Time'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(20, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Moon Size tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -250));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Moon Size Calculator'));
      await tester.pumpAndSettle();

      expect(find.text('📏 Moon Size Calculator'), findsOneWidget);
      expect(find.text('Moon Diameter on Sensor'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(40, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Sun & Terrain Elevation tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(currentSunAltitude: 30.0),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sun & Terrain Elevation'));
      await tester.pumpAndSettle();

      expect(find.text('🏔️ Sun & Terrain Elevation'), findsOneWidget);
      expect(find.text('Current Sun Altitude'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(20, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Distance & Bearing tool navigation and interaction', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(currentLatitude: 21.0, currentLongitude: 105.0),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Distance & Bearing'));
      await tester.pumpAndSettle();

      expect(find.text('🧭 Distance & Bearing'), findsOneWidget);
      expect(find.text('Great Circle Distance'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(30, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Field Kit Tools'), findsOneWidget);
    });

    testWidgets('Hides tools when disabled via feature gate', (tester) async {
      FeatureGateService().reset();
      FeatureGateService().initialize(
        source: InMemoryConfigSource({
          'fov_calculator': const FeatureConfig(id: 'fov_calculator', displayNameKey: '', category: 'tools', state: FeatureState.disabled),
          'focus_stack_calculator': const FeatureConfig(id: 'focus_stack_calculator', displayNameKey: '', category: 'tools', state: FeatureState.enabled),
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: FieldKitView(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('FOV Calculator'), findsNothing);
      expect(find.text('Focus Stack Calculator'), findsOneWidget);
    });
  });
}
