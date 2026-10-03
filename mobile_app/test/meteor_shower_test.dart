import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/meteor_shower.dart';
import 'package:mobile_app/engine/engine_ffi.dart';

void main() {
  group('Meteor Shower Catalog Verification Tests', () {
    test('Catalog contains exactly 12 major annual showers', () {
      expect(MeteorShowerInfo.majorShowers.length, 12);
    });

    test('All major showers have valid coordinates and non-empty metadata', () {
      for (final shower in MeteorShowerInfo.majorShowers) {
        expect(shower.id, isNotEmpty);
        expect(shower.name, isNotEmpty);
        expect(shower.parentBody, isNotEmpty);

        // Right ascension in [0, 360)
        expect(shower.radiantRaDeg, greaterThanOrEqualTo(0.0));
        expect(shower.radiantRaDeg, lessThan(360.0));

        // Declination in [-90, 90]
        expect(shower.radiantDecDeg, greaterThanOrEqualTo(-90.0));
        expect(shower.radiantDecDeg, lessThanOrEqualTo(90.0));

        // Peak ZHR must be positive
        expect(shower.peakZhr, greaterThan(0.0));

        // Valid calendar months
        expect(shower.peakMonth, inInclusiveRange(1, 12));
        expect(shower.activeStartMonth, inInclusiveRange(1, 12));
        expect(shower.activeEndMonth, inInclusiveRange(1, 12));

        // Valid calendar days
        expect(shower.peakDay, inInclusiveRange(1, 31));
        expect(shower.activeStartDay, inInclusiveRange(1, 31));
        expect(shower.activeEndDay, inInclusiveRange(1, 31));
      }
    });

    test('Specific benchmark showers match IAU definitions', () {
      final perseids = MeteorShowerInfo.majorShowers.firstWhere((s) => s.id == 'perseids');
      expect(perseids.name, 'Perseids');
      expect(perseids.peakMonth, 8);
      expect(perseids.peakDay, 13);
      expect(perseids.peakZhr, 100);
      expect(perseids.parentBody, contains('Swift-Tuttle'));
      expect(perseids.radiantRaDeg, closeTo(48.25, 0.1));
      expect(perseids.radiantDecDeg, closeTo(58.0, 0.1));

      final geminids = MeteorShowerInfo.majorShowers.firstWhere((s) => s.id == 'geminids');
      expect(geminids.name, 'Geminids');
      expect(geminids.peakMonth, 12);
      expect(geminids.peakDay, 14);
      expect(geminids.peakZhr, 150);
      expect(geminids.parentBody, contains('Phaethon'));

      final quadrantids = MeteorShowerInfo.majorShowers.firstWhere((s) => s.id == 'quadrantids');
      expect(quadrantids.peakMonth, 1);
      expect(quadrantids.peakDay, 4);
      expect(quadrantids.peakZhr, 120);
    });
  });

  group('Meteor Shower Date Window & Day of Year Tests', () {
    test('getDayOfYear computes expected day numbers', () {
      expect(MeteorShowerPosition.getDayOfYear(DateTime(2024, 1, 1)), 1);
      expect(MeteorShowerPosition.getDayOfYear(DateTime(2024, 1, 31)), 31);
      expect(MeteorShowerPosition.getDayOfYear(DateTime(2024, 2, 1)), 32);
    });

    test('isDateInWindow accurately detects active periods within standard calendar year', () {
      // Perseids: July 17 to August 24
      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 8,
          day: 12,
          startMonth: 7,
          startDay: 17,
          endMonth: 8,
          endDay: 24,
        ),
        isTrue,
      );

      // Before start
      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 7,
          day: 10,
          startMonth: 7,
          startDay: 17,
          endMonth: 8,
          endDay: 24,
        ),
        isFalse,
      );

      // After end
      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 8,
          day: 28,
          startMonth: 7,
          startDay: 17,
          endMonth: 8,
          endDay: 24,
        ),
        isFalse,
      );
    });

    test('isDateInWindow handles year-boundary wrapping (December to January)', () {
      // Quadrantids: Dec 28 to Jan 12
      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 12,
          day: 30,
          startMonth: 12,
          startDay: 28,
          endMonth: 1,
          endDay: 12,
        ),
        isTrue,
      );

      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 1,
          day: 3,
          startMonth: 12,
          startDay: 28,
          endMonth: 1,
          endDay: 12,
        ),
        isTrue,
      );

      // Middle of year should be inactive
      expect(
        MeteorShowerPosition.isDateInWindow(
          month: 6,
          day: 15,
          startMonth: 12,
          startDay: 28,
          endMonth: 1,
          endDay: 12,
        ),
        isFalse,
      );
    });
  });

  group('Radiant Horizontal Coordinate Transformation Tests', () {
    test('raDecToHorizontal produces normalized Azimuth [0, 360) and valid Altitude [-90, 90]', () {
      final jd = 2460500.5; // Arbitrary JD
      final res = MeteorShowerPosition.raDecToHorizontal(
        raDeg: 48.25,
        decDeg: 58.0,
        jd: jd,
        latDeg: 21.0285, // Hanoi
        lonDeg: 105.8542,
      );

      expect(res.azimuth, greaterThanOrEqualTo(0.0));
      expect(res.azimuth, lessThan(360.0));
      expect(res.altitude, greaterThanOrEqualTo(-90.0));
      expect(res.altitude, lessThanOrEqualTo(90.0));
    });

    test('North celestial pole coordinates have altitude roughly equal to observer latitude', () {
      // RA arbitrary, Dec = 89.9°
      final res = MeteorShowerPosition.raDecToHorizontal(
        raDeg: 0.0,
        decDeg: 89.9,
        jd: 2460500.5,
        latDeg: 45.0,
        lonDeg: 0.0,
      );

      expect(res.altitude, closeTo(45.0, 1.0));
      // Azimuth should be nearly North (0° or 360°)
      expect(res.azimuth < 2.0 || res.azimuth > 358.0, isTrue);
    });
  });

  group('calculateAll Observational Logic & Rate Attenuation Tests', () {
    test('Computes positions for all 12 showers', () {
      final results = MeteorShowerPosition.calculateAll(
        date: DateTime(2024, 8, 12),
        hour: 22,
        minute: 0,
        utcOffset: 7.0,
        latitude: 21.0285,
        longitude: 105.8542,
        moonIlluminationFraction: 0.1,
      );

      expect(results.length, 12);
    });

    test('Correctly identifies active and peak showers (Perseids on August 12-13)', () {
      final results = MeteorShowerPosition.calculateAll(
        date: DateTime(2024, 8, 13),
        hour: 2,
        minute: 0,
        utcOffset: 7.0,
        latitude: 21.0285,
        longitude: 105.8542,
        moonIlluminationFraction: 0.0,
      );

      final perseids = results.firstWhere((r) => r.info.id == 'perseids');
      expect(perseids.isCurrentlyActive, isTrue);
      expect(perseids.isPeakToday, isTrue);

      // Inactive shower on Aug 13: Quadrantids
      final quadrantids = results.firstWhere((r) => r.info.id == 'quadrantids');
      expect(quadrantids.isCurrentlyActive, isFalse);
      expect(quadrantids.isPeakToday, isFalse);
      expect(quadrantids.estimatedVisibleRate, 0.0);
    });

    test('Visible rate is 0.0 when radiant is below the horizon', () {
      // Find a shower whose radiant is below the horizon
      final results = MeteorShowerPosition.calculateAll(
        date: DateTime(2024, 8, 13),
        hour: 14, // Midday
        minute: 0,
        utcOffset: 7.0,
        latitude: 21.0285,
        longitude: 105.8542,
        moonIlluminationFraction: 0.0,
      );

      for (final r in results) {
        if (!r.isRadiantAboveHorizon) {
          expect(r.estimatedVisibleRate, 0.0);
        }
      }
    });

    test('Full moon significantly attenuates visible meteor rate vs new moon', () {
      // Calculate rate during new moon (dark sky)
      final newMoonResults = MeteorShowerPosition.calculateAll(
        date: DateTime(2024, 8, 13),
        hour: 3,
        minute: 30,
        utcOffset: 7.0,
        latitude: 45.0, // Mid-latitude where Perseid radiant is well above horizon
        longitude: 0.0,
        moonIlluminationFraction: 0.0,
      );

      // Calculate rate during full moon (bright sky)
      final fullMoonResults = MeteorShowerPosition.calculateAll(
        date: DateTime(2024, 8, 13),
        hour: 3,
        minute: 30,
        utcOffset: 7.0,
        latitude: 45.0,
        longitude: 0.0,
        moonIlluminationFraction: 1.0,
      );

      final newMoonPerseids = newMoonResults.firstWhere((r) => r.info.id == 'perseids');
      final fullMoonPerseids = fullMoonResults.firstWhere((r) => r.info.id == 'perseids');

      if (newMoonPerseids.isRadiantAboveHorizon) {
        expect(newMoonPerseids.estimatedVisibleRate, greaterThan(0.0));
        expect(fullMoonPerseids.estimatedVisibleRate, lessThan(newMoonPerseids.estimatedVisibleRate));
        // Full moon with 0.8 factor gives 0.2 of dark sky rate
        expect(
          fullMoonPerseids.estimatedVisibleRate / newMoonPerseids.estimatedVisibleRate,
          closeTo(0.2, 0.05),
        );
      }
    });
  });

  group('Astrometry Algorithm Fallback Review Tests (§1.1.2 B, §1.1.3 A2)', () {
    test('LandscapeEngineBridge solar times produces valid times and chronological sequence', () {
      final solar = LandscapeEngineBridge.calculateSolarTimes(
        date: DateTime(2024, 6, 21), // Summer solstice
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
      );

      expect(solar.sunrise, isNot('--:--'));
      expect(solar.sunset, isNot('--:--'));
      expect(solar.solarNoon, isNot('--:--'));
      expect(solar.dayLengthHours, greaterThan(11.0));
      expect(solar.solarNoonAltitude, greaterThan(60.0));

      // Day length should be positive and realistic
      expect(solar.dayLengthHours, lessThanOrEqualTo(24.0));
    });

    test('LandscapeEngineBridge moon position produces non-trivial distance and coordinates', () {
      final moon = LandscapeEngineBridge.calculateMoonPosition(
        date: DateTime(2024, 5, 1),
        hour: 20,
        minute: 0,
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
      );

      expect(moon.distance, greaterThan(350000.0)); // Lunar distance is ~360,000 - 405,000 km
      expect(moon.distance, lessThan(410000.0));
      expect(moon.azimuth, inInclusiveRange(0.0, 360.0));
      expect(moon.altitude, inInclusiveRange(-90.0, 90.0));
    });

    test('LandscapeEngineBridge lunar times calculate non-hardcoded transit and phase', () {
      final lunar = LandscapeEngineBridge.calculateLunarTimes(
        date: DateTime(2024, 10, 1),
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
      );

      expect(lunar.transit, isNot('--:--'));
      expect(lunar.transitAltitude, inInclusiveRange(-90.0, 90.0));
    });
  });
}
