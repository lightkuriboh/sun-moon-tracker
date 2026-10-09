import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/ephemeris_models.dart';

void main() {
  group('Ephemeris Data Models Unit Tests', () {
    test('CelestialPosition instantiates and preserves values', () {
      const pos = CelestialPosition(
        azimuth: 187.5,
        altitude: 68.2,
        distance: 1.002,
        isAboveHorizon: true,
      );

      expect(pos.azimuth, 187.5);
      expect(pos.altitude, 68.2);
      expect(pos.distance, 1.002);
      expect(pos.isAboveHorizon, isTrue);
    });

    test('TimePointData formats correctly', () {
      final tp = TimePointData(
        hour: 6,
        minute: 5,
        second: 30,
        formattedTime: "06:05",
        valid: true,
      );

      expect(tp.hour, 6);
      expect(tp.minute, 5);
      expect(tp.second, 30);
      expect(tp.formattedTime, "06:05");
      expect(tp.valid, isTrue);
    });

    test('SolarTimesData retains all photography and twilight slots', () {
      final st = SolarTimesData(
        sunrise: "06:02",
        sunset: "18:12",
        solarNoon: "12:07",
        solarNoonAltitude: 38.5,
        dayLengthHours: 12.1,
        goldenHourMorning: "05:41 - 06:46",
        goldenHourEvening: "17:28 - 18:32",
        blueHourMorning: "05:20 - 05:41",
        blueHourEvening: "18:32 - 18:45",
        civilDawn: "05:41",
        civilDusk: "18:32",
        nauticalDawn: "05:15",
        nauticalDusk: "18:58",
        astroDawn: "04:48",
        astroDusk: "19:25",
      );

      expect(st.sunrise, "06:02");
      expect(st.sunset, "18:12");
      expect(st.dayLengthHours, 12.1);
      expect(st.goldenHourMorning, "05:41 - 06:46");
      expect(st.blueHourEvening, "18:32 - 18:45");
    });

    test('MoonPhaseData calculation properties', () {
      final mp = MoonPhaseData(
        phaseType: 4,
        name: "Full Moon",
        illuminationFraction: 0.99,
        illuminationPercent: 99,
        ageDays: 14.8,
        daysToFullMoon: 0.2,
        daysToNewMoon: 14.7,
      );

      expect(mp.name, "Full Moon");
      expect(mp.phaseType, 4);
      expect(mp.illuminationPercent, 99);
      expect(mp.ageDays, 14.8);
    });

    test('TrajectoryPointData validates format', () {
      final pt = TrajectoryPointData(
        hour: 14,
        minute: 30,
        timeStr: "14:30",
        azimuth: 220.5,
        altitude: 45.2,
        isAboveHorizon: true,
      );

      expect(pt.hour, 14);
      expect(pt.minute, 30);
      expect(pt.timeStr, "14:30");
      expect(pt.azimuth, 220.5);
      expect(pt.altitude, 45.2);
      expect(pt.isAboveHorizon, isTrue);
    });

    test('ObserverLocation coordinates', () {
      final loc = ObserverLocation(
        name: "Mt. Fuji",
        latitude: 35.3606,
        longitude: 138.7274,
        utcOffsetHours: 9.0,
      );

      expect(loc.name, "Mt. Fuji");
      expect(loc.latitude, 35.3606);
      expect(loc.longitude, 138.7274);
      expect(loc.utcOffsetHours, 9.0);
    });

    test('MilkyWayData holds corePosition and planePoints', () {
      const core = CelestialPosition(
        azimuth: 245.0,
        altitude: 42.0,
        distance: 26000.0,
        isAboveHorizon: true,
      );
      const mw = MilkyWayData(
        corePosition: core,
        planePoints: [
          TrajectoryPointData(hour: 0, minute: 0, timeStr: "0°", azimuth: 245, altitude: 42, isAboveHorizon: true),
        ],
        isCoreAboveHorizon: true,
      );

      expect(mw.corePosition.azimuth, 245.0);
      expect(mw.corePosition.altitude, 42.0);
      expect(mw.isCoreAboveHorizon, isTrue);
      expect(mw.planePoints.length, 1);
    });

    test('MilkyWayDisplayMode supports virtual and line modes', () {
      expect(MilkyWayDisplayMode.values, contains(MilkyWayDisplayMode.virtual));
      expect(MilkyWayDisplayMode.values, contains(MilkyWayDisplayMode.line));
      expect(MilkyWayDisplayMode.values.length, 2);
    });

    test('LunarTimesData instantiates and preserves values', () {
      const lt = LunarTimesData(
        moonrise: "18:30",
        moonset: "05:45",
        transit: "00:15",
        transitAltitude: 62.5,
        alwaysUp: false,
        alwaysDown: false,
      );
      expect(lt.moonrise, "18:30");
      expect(lt.moonset, "05:45");
      expect(lt.transit, "00:15");
      expect(lt.transitAltitude, 62.5);
      expect(lt.alwaysUp, isFalse);
      expect(lt.alwaysDown, isFalse);
    });

    test('Constellation models instantiate and preserve values', () {
      const starDef = ConstellationStarDef(
        name: "Betelgeuse",
        raHours: 5.92,
        decDeg: 7.41,
        magnitude: 0.5,
      );
      expect(starDef.name, "Betelgeuse");
      expect(starDef.raHours, 5.92);
      expect(starDef.decDeg, 7.41);
      expect(starDef.magnitude, 0.5);

      const constDef = ConstellationDef(
        id: "orion",
        name: "Orion",
        englishName: "The Hunter",
        category: "Iconic",
        description: "Prominent winter constellation",
        stars: [starDef],
        lines: [[0, 0]],
      );
      expect(constDef.id, "orion");
      expect(constDef.name, "Orion");
      expect(constDef.stars.length, 1);

      const star = ConstellationStar(
        name: "Betelgeuse",
        azimuth: 120.0,
        altitude: 45.0,
        magnitude: 0.5,
        isAboveHorizon: true,
      );
      expect(star.name, "Betelgeuse");
      expect(star.azimuth, 120.0);
      expect(star.altitude, 45.0);
      expect(star.isAboveHorizon, isTrue);

      const constData = ConstellationData(
        id: "orion",
        name: "Orion",
        englishName: "The Hunter",
        category: "Iconic",
        description: "Prominent winter constellation",
        stars: [star],
        lines: [[0, 0]],
        centerAzimuth: 120.0,
        centerAltitude: 45.0,
        isAnyStarAboveHorizon: true,
      );
      expect(constData.id, "orion");
      expect(constData.isAnyStarAboveHorizon, isTrue);
    });
  });
}
