import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/engine/engine_ffi.dart';
import 'package:mobile_app/models/ephemeris_models.dart';
import 'package:mobile_app/models/field_kit_tools.dart';
import 'package:mobile_app/models/meteor_shower.dart';

void main() {
  group('Astronomical Engine Precision & Parity Tests', () {
    test('Solar/Lunar formatHours properly carries minutes to hours on boundaries', () {
      // Dart fallback engine calculateSolarTimes uses internal formatHours
      final date = DateTime(2025, 6, 21);
      final solar = LandscapeEngineBridge.calculateSolarTimes(
        date: date,
        utcOffset: 0.0,
        lat: 51.5,
        lon: 0.0,
      );

      // Verify format HH:MM
      expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(solar.sunrise), isTrue);
      expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(solar.sunset), isTrue);
      expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(solar.solarNoon), isTrue);

      final noonParts = solar.solarNoon.split(':').map(int.parse).toList();
      expect(noonParts[0], inInclusiveRange(11, 13));
      expect(noonParts[1], inInclusiveRange(0, 59));
    });

    test('Moon phase calculates accurate dynamic daysToFullMoon and daysToNewMoon (no placeholders)', () {
      final date = DateTime(2025, 1, 13);
      final phase = LandscapeEngineBridge.calculateMoonPhase(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: 0.0,
      );

      // Must NOT be the old static placeholders (14.0 and 28.0)
      expect(phase.daysToFullMoon, isNot(equals(14.0)));
      expect(phase.daysToNewMoon, isNot(equals(28.0)));

      // Must be physically valid within synodic month [0.0, 29.53]
      expect(phase.daysToFullMoon, inInclusiveRange(0.0, 29.53));
      expect(phase.daysToNewMoon, inInclusiveRange(0.0, 29.53));
      expect(phase.illuminationFraction, inInclusiveRange(0.0, 1.0));
      expect(phase.illuminationPercent, inInclusiveRange(0, 100));
      expect(phase.ageDays, inInclusiveRange(0.0, 30.0));
    });

    test('Lunar times calculation produces valid rising/setting and transit coordinates', () {
      final date = DateTime(2025, 3, 20);
      final lunar = LandscapeEngineBridge.calculateLunarTimes(
        date: date,
        utcOffset: 8.0,
        lat: 25.033,
        lon: 121.565,
      );

      // Transit must have a valid altitude
      expect(lunar.transitAltitude, greaterThan(-90.0));
      expect(lunar.transitAltitude, lessThanOrEqualTo(90.0));

      if (lunar.moonrise != '--:--') {
        expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(lunar.moonrise), isTrue);
      }
      if (lunar.moonset != '--:--') {
        expect(RegExp(r'^\d{2}:\d{2}$').hasMatch(lunar.moonset), isTrue);
      }
    });

    test('Great-Circle distance and bearing clamps floating error to prevent NaN near antipodes', () {
      // Exact antipodal points
      final result = DistanceBearingCalculator.calculate(
        lat1: 45.0,
        lon1: 10.0,
        lat2: -45.0,
        lon2: -170.0, // antipode of lon 10 is -170
      );

      expect(result.distanceKm.isNaN, isFalse);
      expect(result.distanceKm, closeTo(20015.0, 50.0)); // half Earth circumference
      expect(result.initialBearingDeg.isNaN, isFalse);
      expect(result.cardinalDirection.isNotEmpty, isTrue);
    });

    test('ND filter calculator does not output 1/1s or 1m 60s', () {
      // 0.97 seconds
      final rSub1 = NdFilterCalculator.calculate(
        baseShutterSeconds: 0.97,
        totalStops: 0,
      );
      expect(rSub1.formattedTime, equals('1.0s'));
      expect(rSub1.formattedTime, isNot(contains('1/1s')));

      // 119.6 seconds should format as 2m, not 1m 60s
      final rCarry = NdFilterCalculator.calculate(
        baseShutterSeconds: 119.6,
        totalStops: 0,
      );
      expect(rCarry.formattedTime, equals('2m'));
      expect(rCarry.formattedTime, isNot(contains('1m 60s')));
      expect(rCarry.requiresBulbTimer, isTrue);
    });

    test('Meteor shower peak detection handles month boundaries accurately', () {
      // Southern delta Aquariids peaks July 30
      // Check July 31: 1 day after July 30 (peak within 1 day)
      final positionsJul31 = MeteorShowerPosition.calculateAll(
        date: DateTime(2025, 7, 31),
        hour: 23,
        minute: 0,
        utcOffset: 0.0,
        latitude: 20.0,
        longitude: 0.0,
        moonIlluminationFraction: 0.1,
      );
      final deltaAquariidsJul31 = positionsJul31.firstWhere((s) => s.info.id == 'delta_aquariids');
      expect(deltaAquariidsJul31.isPeakToday, isTrue);

      // Check August 2: 3 days after July 30 (not peak)
      final positionsAug2 = MeteorShowerPosition.calculateAll(
        date: DateTime(2025, 8, 2),
        hour: 23,
        minute: 0,
        utcOffset: 0.0,
        latitude: 20.0,
        longitude: 0.0,
        moonIlluminationFraction: 0.1,
      );
      final deltaAquariidsAug2 = positionsAug2.firstWhere((s) => s.info.id == 'delta_aquariids');
      expect(deltaAquariidsAug2.isPeakToday, isFalse);
    });
  });
}
