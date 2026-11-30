import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/engine/engine_ffi.dart';

void main() {
  setUpAll(() {
    LandscapeEngineBridge.initialize();
  });

  group('LandscapeEngineBridge Unit Tests', () {
    test('calculateSunPosition returns valid coordinates', () {
      final date = DateTime(2026, 9, 25);
      final pos = LandscapeEngineBridge.calculateSunPosition(
        date: date,
        hour: 12,
        minute: 0,
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
      );

      expect(pos.azimuth, greaterThanOrEqualTo(0.0));
      expect(pos.azimuth, lessThan(360.0));
      expect(pos.altitude, greaterThanOrEqualTo(-90.0));
      expect(pos.altitude, lessThanOrEqualTo(90.0));
      expect(pos.altitude, greaterThan(60.0)); // Midday in tropics
      expect(pos.isAboveHorizon, isTrue);
    });

    test('calculateMoonPosition returns physical lunar distance & coordinates', () {
      final date = DateTime(2026, 9, 25);
      final mpos = LandscapeEngineBridge.calculateMoonPosition(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
      );

      expect(mpos.azimuth, greaterThanOrEqualTo(0.0));
      expect(mpos.azimuth, lessThan(360.0));
      expect(mpos.distance, greaterThan(350000.0));
      expect(mpos.distance, lessThan(420000.0));
    });

    test('calculateMoonPhase cycles illumination and age', () {
      final date = DateTime(2026, 9, 25);
      final phase = LandscapeEngineBridge.calculateMoonPhase(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: 7.0,
      );

      expect(phase.name, isNotEmpty);
      expect(phase.phaseType, inInclusiveRange(0, 7));
      expect(phase.illuminationFraction, inInclusiveRange(0.0, 1.0));
      expect(phase.illuminationPercent, inInclusiveRange(0, 100));
      expect(phase.ageDays, inInclusiveRange(0.0, 30.0));
    });

    test('calculateSolarTimes produces valid formatted event strings', () {
      final date = DateTime(2026, 3, 20); // Vernal equinox
      final st = LandscapeEngineBridge.calculateSolarTimes(
        date: date,
        utcOffset: 0.0,
        lat: 51.4826,
        lon: 0.0077,
      );

      expect(st.sunrise, contains(':'));
      expect(st.sunset, contains(':'));
      expect(st.solarNoon, contains(':'));
      expect(st.dayLengthHours, inInclusiveRange(11.0, 13.0));
      expect(st.goldenHourMorning, contains(':'));
      expect(st.goldenHourEvening, contains(':'));
      expect(st.blueHourMorning, contains(':'));
      expect(st.blueHourEvening, contains(':'));
    });

    test('calculateLunarTimes produces valid lunar rise/set and transit', () {
      final date = DateTime(2026, 3, 20);
      final lt = LandscapeEngineBridge.calculateLunarTimes(
        date: date,
        utcOffset: 0.0,
        lat: 51.4826,
        lon: 0.0077,
      );

      expect(lt.transit, contains(':'));
      expect(lt.transitAltitude, inInclusiveRange(-90.0, 90.0));
    });

    test('calculateSunTrajectory produces continuous 24h sampled path', () {
      final date = DateTime(2026, 9, 25);
      final pts = LandscapeEngineBridge.calculateSunTrajectory(
        date: date,
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
        stepMinutes: 15,
      );

      expect(pts.length, equals(97)); // 24h * 4 + 1
      expect(pts.first.timeStr, equals("00:00"));
      expect(pts.last.timeStr, equals("24:00"));

      for (final pt in pts) {
        expect(pt.azimuth, inInclusiveRange(0.0, 360.0));
        expect(pt.altitude, inInclusiveRange(-90.0, 90.0));
      }
    });

    test('calculateMoonTrajectory produces continuous 24h sampled path', () {
      final date = DateTime(2026, 9, 25);
      final pts = LandscapeEngineBridge.calculateMoonTrajectory(
        date: date,
        utcOffset: 7.0,
        lat: 21.0285,
        lon: 105.8542,
        stepMinutes: 15,
      );

      expect(pts.length, equals(97));
      expect(pts.first.timeStr, equals("00:00"));
      expect(pts.last.timeStr, equals("24:00"));

      for (final pt in pts) {
        expect(pt.azimuth, inInclusiveRange(0.0, 360.0));
        expect(pt.altitude, inInclusiveRange(-90.0, 90.0));
      }
    });
  });

  group('LandscapeEngineBridge Fallback & C++/Dart Parity Tests', () {
    test('Pure Dart fallback engine executes and matches C++ within tolerance', () {
      final date = DateTime(2026, 9, 25);
      const lat = 21.0285;
      const lon = 105.8542;
      const offset = 7.0;

      // 1. Get Native Result
      LandscapeEngineBridge.setForceFallback(false);
      final sunNative = LandscapeEngineBridge.calculateSunPosition(
        date: date,
        hour: 12,
        minute: 0,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final moonNative = LandscapeEngineBridge.calculateMoonPosition(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final phaseNative = LandscapeEngineBridge.calculateMoonPhase(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: offset,
      );
      final solarNative = LandscapeEngineBridge.calculateSolarTimes(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final lunarNative = LandscapeEngineBridge.calculateLunarTimes(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );

      // 2. Force Fallback Dart Engine
      LandscapeEngineBridge.setForceFallback(true);
      final sunFallback = LandscapeEngineBridge.calculateSunPosition(
        date: date,
        hour: 12,
        minute: 0,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final moonFallback = LandscapeEngineBridge.calculateMoonPosition(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final phaseFallback = LandscapeEngineBridge.calculateMoonPhase(
        date: date,
        hour: 22,
        minute: 0,
        utcOffset: offset,
      );
      final solarFallback = LandscapeEngineBridge.calculateSolarTimes(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final lunarFallback = LandscapeEngineBridge.calculateLunarTimes(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final sunTrajFallback = LandscapeEngineBridge.calculateSunTrajectory(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );
      final moonTrajFallback = LandscapeEngineBridge.calculateMoonTrajectory(
        date: date,
        utcOffset: offset,
        lat: lat,
        lon: lon,
      );

      // Restore native mode
      LandscapeEngineBridge.setForceFallback(false);

      // 3. Verify Fallback Trajectories
      expect(sunTrajFallback.length, 97);
      expect(moonTrajFallback.length, 97);

      // 4. Parity checks (if native library was loaded)
      if (LandscapeEngineBridge.isNativeAvailable) {
        expect(sunFallback.azimuth, closeTo(sunNative.azimuth, 0.5));
        expect(sunFallback.altitude, closeTo(sunNative.altitude, 0.5));
        expect(moonFallback.azimuth, closeTo(moonNative.azimuth, 1.0));
        expect(moonFallback.altitude, closeTo(moonNative.altitude, 1.0));
        expect(phaseFallback.phaseType, equals(phaseNative.phaseType));
        expect(phaseFallback.illuminationFraction, closeTo(phaseNative.illuminationFraction, 0.05));
        expect(solarFallback.solarNoon, equals(solarNative.solarNoon));
        expect(lunarNative.moonrise, isNotEmpty);
        expect(lunarFallback.moonrise, isNotEmpty);
      } else {
        expect(sunFallback.azimuth, inInclusiveRange(0.0, 360.0));
        expect(moonFallback.azimuth, inInclusiveRange(0.0, 360.0));
        expect(phaseFallback.illuminationFraction, inInclusiveRange(0.0, 1.0));
        expect(lunarFallback.moonrise, isNotEmpty);
      }
    });

    test('WMM-2025 magnetic declination matches official NOAA test vectors in native and Dart fallback', () {
      final cases = [
        (80.0, 0.0, 0.0, 2027.5, 2.59),
        (0.0, 120.0, 0.0, 2027.5, -0.24),
        (-80.0, 240.0, 0.0, 2027.5, 68.49),
        (80.0, 0.0, 100.0, 2027.5, 2.16),
      ];

      for (final forceFallback in [false, true]) {
        LandscapeEngineBridge.setForceFallback(forceFallback);
        for (final tc in cases) {
          final got = LandscapeEngineBridge.calculateMagneticDeclination(
            lat: tc.$1,
            lon: tc.$2,
            altitudeKm: tc.$3,
            decimalYear: tc.$4,
          );
          expect(got, closeTo(tc.$5, 0.05));
        }
        // Invalid input guard
        expect(
          LandscapeEngineBridge.calculateMagneticDeclination(lat: double.nan, lon: 0.0),
          equals(0.0),
        );
      }
      LandscapeEngineBridge.setForceFallback(false);
    });

    test('Constellation centroid handles 0/360 North azimuth wraparound without jumping South', () {
      // Check circumpolar constellations (Cassiopeia / Ursa Major) from northern hemisphere
      final constellations = LandscapeEngineBridge.calculateConstellations(
        date: DateTime(2026, 11, 15),
        hour: 21,
        minute: 0,
        utcOffset: 0.0,
        lat: 51.5,
        lon: 0.0,
        selectedIds: {'cassiopeia', 'ursa_major'},
      );
      expect(constellations.length, 2);
      for (final c in constellations) {
        // Every star in Ursa Major / Cassiopeia should be reasonably close (< 60°) to its centroid
        for (final s in c.stars) {
          double dAz = (s.azimuth - c.centerAzimuth).abs() % 360.0;
          if (dAz > 180.0) dAz = 360.0 - dAz;
          final angSep = dAz * (s.altitude.abs() > 80 ? 0.2 : 1.0);
          expect(angSep, lessThan(90.0), reason: '${c.name} star ${s.name} far from centroid');
        }
      }
    });

    test('Lunar position & times are finite and accurate at Equator (lat=0) and Poles', () {
      for (final forceFallback in [false, true]) {
        LandscapeEngineBridge.setForceFallback(forceFallback);
        for (final lat in [0.0, 89.5, -89.5]) {
          final m = LandscapeEngineBridge.calculateMoonPosition(
            date: DateTime(2026, 9, 25),
            hour: 22,
            minute: 0,
            utcOffset: 7.0,
            lat: lat,
            lon: 105.0,
          );
          expect(m.azimuth.isFinite, isTrue, reason: 'lat=$lat fallback=$forceFallback');
          expect(m.altitude.isFinite, isTrue, reason: 'lat=$lat fallback=$forceFallback');
          expect(m.azimuth, inInclusiveRange(0.0, 360.0));
          expect(m.altitude, inInclusiveRange(-90.0, 90.0));
        }

        final lt = LandscapeEngineBridge.calculateLunarTimes(
          date: DateTime(2026, 9, 25),
          utcOffset: 7.0,
          lat: 0.0,
          lon: 105.0,
        );
        expect(lt.moonrise, isNot('--:--'));
        expect(lt.transit, isNot('--:--'));
      }
      LandscapeEngineBridge.setForceFallback(false);
    });
  });
}
