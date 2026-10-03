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
      const tp = TimePointData(
        hour: 6,
        minute: 5,
        second: 30,
        formattedTime: "06:05",
        valid: true,
      );

      expect(tp.hour, 6);
      expect(tp.minute, 5);
      expect(tp.formattedTime, "06:05");
      expect(tp.valid, isTrue);
    });

    test('SolarTimesData retains all photography and twilight slots', () {
      const st = SolarTimesData(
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
      const mp = MoonPhaseData(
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
      const pt = TrajectoryPointData(
        hour: 14,
        minute: 30,
        timeStr: "14:30",
        azimuth: 220.5,
        altitude: 45.2,
        isAboveHorizon: true,
      );

      expect(pt.timeStr, "14:30");
      expect(pt.azimuth, 220.5);
      expect(pt.altitude, 45.2);
      expect(pt.isAboveHorizon, isTrue);
    });

    test('ObserverLocation coordinates', () {
      const loc = ObserverLocation(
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
  });
}
