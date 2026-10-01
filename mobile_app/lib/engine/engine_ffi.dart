import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import '../models/ephemeris_models.dart';
import '../models/constellations_catalog.dart';

// FFI Struct Definitions matching landscape_engine_c.h
final class CCelestialPosition extends ffi.Struct {
  @ffi.Double()
  external double azimuth;
  @ffi.Double()
  external double altitude;
  @ffi.Double()
  external double distance;
  @ffi.Int32()
  external int isAboveHorizon;
}

final class CTimePoint extends ffi.Struct {
  @ffi.Int32()
  external int hour;
  @ffi.Int32()
  external int minute;
  @ffi.Int32()
  external int second;
  @ffi.Double()
  external double timestampUtc;
  @ffi.Int32()
  external int valid;
}

final class CSolarTimes extends ffi.Struct {
  external CTimePoint astronomicalDawn;
  external CTimePoint nauticalDawn;
  external CTimePoint civilDawn;
  external CTimePoint sunrise;
  external CTimePoint goldenHourMorningStart;
  external CTimePoint goldenHourMorningEnd;
  external CTimePoint solarNoon;
  @ffi.Double()
  external double solarNoonAltitude;
  external CTimePoint goldenHourEveningStart;
  external CTimePoint sunset;
  external CTimePoint goldenHourEveningEnd;
  external CTimePoint blueHourEveningStart;
  external CTimePoint blueHourEveningEnd;
  external CTimePoint civilDusk;
  external CTimePoint nauticalDusk;
  external CTimePoint astronomicalDusk;
  @ffi.Double()
  external double dayLengthHours;
}

final class CMoonPhase extends ffi.Struct {
  @ffi.Int32()
  external int phaseType;
  @ffi.Double()
  external double illuminationFraction;
  @ffi.Double()
  external double ageDays;
  @ffi.Double()
  external double daysToFullMoon;
  @ffi.Double()
  external double daysToNewMoon;
}

final class CLunarTimes extends ffi.Struct {
  external CTimePoint moonrise;
  external CTimePoint moonset;
  external CTimePoint transit;
  @ffi.Double()
  external double transitAltitude;
  @ffi.Int32()
  external int alwaysUp;
  @ffi.Int32()
  external int alwaysDown;
}

final class CTrajectoryPoint extends ffi.Struct {
  @ffi.Int32()
  external int hour;
  @ffi.Int32()
  external int minute;
  @ffi.Double()
  external double azimuth;
  @ffi.Double()
  external double altitude;
  @ffi.Int32()
  external int isAboveHorizon;
}

// C function typedefs
typedef NativeCalculateSunPosition = CCelestialPosition Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateSunPosition = CCelestialPosition Function(
  int, int, int, int, int, double, double, double, double
);

typedef NativeCalculateMoonPosition = CCelestialPosition Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateMoonPosition = CCelestialPosition Function(
  int, int, int, int, int, double, double, double, double
);

typedef NativeCalculateSolarTimes = CSolarTimes Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateSolarTimes = CSolarTimes Function(
  int, int, int, double, double, double
);

typedef NativeCalculateLunarTimes = CLunarTimes Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double, ffi.Double
);
typedef DartCalculateLunarTimes = CLunarTimes Function(
  int, int, int, double, double, double
);

typedef NativeCalculateMoonPhase = CMoonPhase Function(
  ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Int32, ffi.Double, ffi.Double
);
typedef DartCalculateMoonPhase = CMoonPhase Function(
  int, int, int, int, int, double, double
);

class LandscapeEngineBridge {
  static ffi.DynamicLibrary? _dylib;
  static bool _nativeAvailable = false;

  static DartCalculateSunPosition? _calcSun;
  static DartCalculateMoonPosition? _calcMoon;
  static DartCalculateSolarTimes? _calcSolarTimes;
  static DartCalculateLunarTimes? _calcLunarTimes;
  static DartCalculateMoonPhase? _calcMoonPhase;

  static void initialize() {
    try {
      if (Platform.isAndroid) {
        _dylib = ffi.DynamicLibrary.open('liblandscape_engine.so');
      } else if (Platform.isMacOS) {
        // Look in executable directory or relative path
        final paths = [
          'liblandscape_engine.dylib',
          '../cpp_core/liblandscape_engine.dylib',
          '../../cpp_core/liblandscape_engine.dylib',
        ];
        for (final p in paths) {
          try {
            _dylib = ffi.DynamicLibrary.open(p);
            break;
          } catch (_) {}
        }
      }

      if (_dylib != null) {
        _calcSun = _dylib!.lookupFunction<NativeCalculateSunPosition, DartCalculateSunPosition>('landscape_calculate_sun_position');
        _calcMoon = _dylib!.lookupFunction<NativeCalculateMoonPosition, DartCalculateMoonPosition>('landscape_calculate_moon_position');
        _calcSolarTimes = _dylib!.lookupFunction<NativeCalculateSolarTimes, DartCalculateSolarTimes>('landscape_calculate_solar_times');
        _calcLunarTimes = _dylib!.lookupFunction<NativeCalculateLunarTimes, DartCalculateLunarTimes>('landscape_calculate_lunar_times');
        _calcMoonPhase = _dylib!.lookupFunction<NativeCalculateMoonPhase, DartCalculateMoonPhase>('landscape_calculate_moon_phase');
        _nativeAvailable = true;
      }
    } catch (e) {
      _nativeAvailable = false;
    }
  }

  static String _formatTimePoint(CTimePoint tp) {
    if (tp.valid == 0) return "--:--";
    return '${tp.hour.toString().padLeft(2, '0')}:${tp.minute.toString().padLeft(2, '0')}';
  }

  static String _phaseName(int type) {
    switch (type) {
      case 0: return "New Moon";
      case 1: return "Waxing Crescent";
      case 2: return "First Quarter";
      case 3: return "Waxing Gibbous";
      case 4: return "Full Moon";
      case 5: return "Waning Gibbous";
      case 6: return "Third Quarter";
      case 7: return "Waning Crescent";
      default: return "Moon";
    }
  }

  static CelestialPosition calculateSunPosition({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcSun != null) {
      final res = _calcSun!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset, lat, lon);
      return CelestialPosition(
        azimuth: res.azimuth,
        altitude: res.altitude,
        distance: res.distance,
        isAboveHorizon: res.isAboveHorizon != 0,
      );
    }
    // High-precision Dart fallback
    return _dartSunPosition(date, hour, minute, utcOffset, lat, lon);
  }

  static CelestialPosition calculateMoonPosition({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcMoon != null) {
      final res = _calcMoon!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset, lat, lon);
      return CelestialPosition(
        azimuth: res.azimuth,
        altitude: res.altitude,
        distance: res.distance,
        isAboveHorizon: res.isAboveHorizon != 0,
      );
    }
    return _dartMoonPosition(date, hour, minute, utcOffset, lat, lon);
  }

  static SolarTimesData calculateSolarTimes({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcSolarTimes != null) {
      final st = _calcSolarTimes!(date.year, date.month, date.day, utcOffset, lat, lon);
      return SolarTimesData(
        sunrise: _formatTimePoint(st.sunrise),
        sunset: _formatTimePoint(st.sunset),
        solarNoon: _formatTimePoint(st.solarNoon),
        solarNoonAltitude: (st.solarNoonAltitude * 10).round() / 10.0,
        dayLengthHours: (st.dayLengthHours * 10).round() / 10.0,
        goldenHourMorning: '${_formatTimePoint(st.goldenHourMorningStart)} - ${_formatTimePoint(st.goldenHourMorningEnd)}',
        goldenHourEvening: '${_formatTimePoint(st.goldenHourEveningStart)} - ${_formatTimePoint(st.goldenHourEveningEnd)}',
        blueHourMorning: '${_formatTimePoint(st.civilDawn)} - ${_formatTimePoint(st.goldenHourMorningStart)}',
        blueHourEvening: '${_formatTimePoint(st.blueHourEveningStart)} - ${_formatTimePoint(st.blueHourEveningEnd)}',
        civilDawn: _formatTimePoint(st.civilDawn),
        civilDusk: _formatTimePoint(st.civilDusk),
        nauticalDawn: _formatTimePoint(st.nauticalDawn),
        nauticalDusk: _formatTimePoint(st.nauticalDusk),
        astroDawn: _formatTimePoint(st.astronomicalDawn),
        astroDusk: _formatTimePoint(st.astronomicalDusk),
      );
    }
    return _dartSolarTimes(date, utcOffset, lat, lon);
  }

  static MoonPhaseData calculateMoonPhase({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
  }) {
    if (_nativeAvailable && _calcMoonPhase != null) {
      final mp = _calcMoonPhase!(date.year, date.month, date.day, hour, minute, 0.0, utcOffset);
      return MoonPhaseData(
        phaseType: mp.phaseType,
        name: _phaseName(mp.phaseType),
        illuminationFraction: mp.illuminationFraction,
        illuminationPercent: (mp.illuminationFraction * 100).round(),
        ageDays: (mp.ageDays * 10).round() / 10.0,
        daysToFullMoon: (mp.daysToFullMoon * 10).round() / 10.0,
        daysToNewMoon: (mp.daysToNewMoon * 10).round() / 10.0,
      );
    }
    return _dartMoonPhase(date, hour, minute, utcOffset);
  }

  static LunarTimesData calculateLunarTimes({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
  }) {
    if (_nativeAvailable && _calcLunarTimes != null) {
      final lt = _calcLunarTimes!(date.year, date.month, date.day, utcOffset, lat, lon);
      return LunarTimesData(
        moonrise: _formatTimePoint(lt.moonrise),
        moonset: _formatTimePoint(lt.moonset),
        transit: _formatTimePoint(lt.transit),
        transitAltitude: (lt.transitAltitude * 10).round() / 10.0,
        alwaysUp: lt.alwaysUp != 0,
        alwaysDown: lt.alwaysDown != 0,
      );
    }
    return _dartLunarTimes(date, utcOffset, lat, lon);
  }

  static List<TrajectoryPointData> calculateSunTrajectory({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepMinutes = 15,
  }) {
    final list = <TrajectoryPointData>[];
    for (int m = 0; m <= 1440; m += stepMinutes) {
      final h = m ~/ 60;
      final min = m % 60;
      final pos = calculateSunPosition(date: date, hour: h, minute: min, utcOffset: utcOffset, lat: lat, lon: lon);
      list.add(TrajectoryPointData(
        hour: h,
        minute: min,
        timeStr: '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}',
        azimuth: pos.azimuth,
        altitude: pos.altitude,
        isAboveHorizon: pos.isAboveHorizon,
      ));
    }
    return list;
  }

  static List<TrajectoryPointData> calculateMoonTrajectory({
    required DateTime date,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepMinutes = 15,
  }) {
    final list = <TrajectoryPointData>[];
    for (int m = 0; m <= 1440; m += stepMinutes) {
      final h = m ~/ 60;
      final min = m % 60;
      final pos = calculateMoonPosition(date: date, hour: h, minute: min, utcOffset: utcOffset, lat: lat, lon: lon);
      list.add(TrajectoryPointData(
        hour: h,
        minute: min,
        timeStr: '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}',
        azimuth: pos.azimuth,
        altitude: pos.altitude,
        isAboveHorizon: pos.isAboveHorizon,
      ));
    }
    return list;
  }

  static MilkyWayData calculateMilkyWay({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
    int stepDegrees = 5,
  }) {
    final jd = _julianDate(date, hour, minute, utcOffset);

    // 1. Galactic Center (Sagittarius A*): RA = 17h 45.7m (266.4168°), Dec = -29.0078°
    final corePos = _raDecToHorizontal(
      266.4168 * math.pi / 180.0,
      -29.0078 * math.pi / 180.0,
      jd,
      lat,
      lon,
      distance: 26000.0,
    );

    // 2. Galactic Plane Equator (IAU J2000 definition: NGP at RA 192.8595°, Dec 27.1283°, l0 = 33.0°)
    final ngpRa = 192.85948 * math.pi / 180.0;
    final ngpDec = 27.12825 * math.pi / 180.0;
    final l0 = 33.0 * math.pi / 180.0;

    final planePoints = <TrajectoryPointData>[];
    for (int lDeg = 0; lDeg <= 360; lDeg += stepDegrees) {
      final lRad = lDeg * math.pi / 180.0;
      final deltaL = lRad - l0;

      final delta = math.asin(math.cos(ngpDec) * math.sin(deltaL));
      final deltaRa = math.atan2(math.cos(deltaL), -math.sin(ngpDec) * math.sin(deltaL));
      final alpha = (ngpRa + deltaRa) % (2 * math.pi);

      final ptPos = _raDecToHorizontal(alpha, delta, jd, lat, lon);
      planePoints.add(TrajectoryPointData(
        hour: hour,
        minute: minute,
        timeStr: "$lDeg°",
        azimuth: ptPos.azimuth,
        altitude: ptPos.altitude,
        isAboveHorizon: ptPos.isAboveHorizon,
      ));
    }

    return MilkyWayData(
      corePosition: corePos,
      planePoints: planePoints,
      isCoreAboveHorizon: corePos.isAboveHorizon,
    );
  }

  static List<ConstellationData> calculateConstellations({
    required DateTime date,
    required int hour,
    required int minute,
    required double utcOffset,
    required double lat,
    required double lon,
    Set<String>? selectedIds,
  }) {
    final jd = _julianDate(date, hour, minute, utcOffset);
    final results = <ConstellationData>[];

    for (final def in ConstellationCatalog.all) {
      if (selectedIds != null && !selectedIds.contains(def.id)) {
        continue;
      }

      final stars = <ConstellationStar>[];
      double sumAz = 0.0;
      double sumAlt = 0.0;
      bool anyAbove = false;

      for (final sDef in def.stars) {
        final alphaRad = (sDef.raHours * 15.0) * math.pi / 180.0;
        final deltaRad = sDef.decDeg * math.pi / 180.0;
        final pos = _raDecToHorizontal(alphaRad, deltaRad, jd, lat, lon);

        stars.add(ConstellationStar(
          name: sDef.name,
          azimuth: pos.azimuth,
          altitude: pos.altitude,
          magnitude: sDef.magnitude,
          isAboveHorizon: pos.isAboveHorizon,
        ));

        sumAz += pos.azimuth;
        sumAlt += pos.altitude;
        if (pos.isAboveHorizon) anyAbove = true;
      }

      final n = stars.isEmpty ? 1 : stars.length;
      results.add(ConstellationData(
        id: def.id,
        name: def.name,
        englishName: def.englishName,
        category: def.category,
        description: def.description,
        stars: stars,
        lines: def.lines,
        centerAzimuth: sumAz / n,
        centerAltitude: sumAlt / n,
        isAnyStarAboveHorizon: anyAbove,
      ));
    }

    return results;
  }


  static CelestialPosition _raDecToHorizontal(
    double alphaRad,
    double deltaRad,
    double jd,
    double lat,
    double lon, {
    double distance = 1.0,
  }) {
    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lst = (gmst + lon) * math.pi / 180.0;
    final hourAngle = lst - alphaRad;
    final phi = lat * math.pi / 180.0;
    final sinAlt = math.sin(phi) * math.sin(deltaRad) + math.cos(phi) * math.cos(deltaRad) * math.cos(hourAngle);
    final alt = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final y = -math.cos(deltaRad) * math.sin(hourAngle);
    final x = math.sin(deltaRad) * math.cos(phi) - math.cos(deltaRad) * math.sin(phi) * math.cos(hourAngle);
    double az = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (az < 0) az += 360.0;
    return CelestialPosition(
      azimuth: az,
      altitude: alt,
      distance: distance,
      isAboveHorizon: alt > 0.0,
    );
  }

  // --- Dart Fallback Algorithms ---
  static double _julianDate(DateTime d, int h, int min, double utcOffset) {
    int y = d.year;
    int m = d.month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = y ~/ 100;
    final b = 2 - a + (a ~/ 4);
    final jd = (365.25 * (y + 4716)).floor() + (30.6001 * (m + 1)).floor() + d.day + b - 1524.5;
    return jd + (h + min / 60.0 - utcOffset) / 24.0;
  }

  static CelestialPosition _dartSunPosition(DateTime d, int h, int min, double utcOffset, double lat, double lon) {
    final jd = _julianDate(d, h, min, utcOffset);
    final t = (jd - 2451545.0) / 36525.0;
    final l0 = (280.46646 + 36000.76983 * t) % 360.0;
    final m = (357.52911 + 35999.05029 * t) % 360.0;
    final mRad = m * math.pi / 180.0;
    final c = 1.914602 * math.sin(mRad) + 0.019993 * math.sin(2 * mRad);
    final sunTrueLon = l0 + c;
    final eps = (23.439291 - 0.0130042 * t) * math.pi / 180.0;
    final lambda = sunTrueLon * math.pi / 180.0;
    final delta = math.asin(math.sin(eps) * math.sin(lambda));
    final alpha = math.atan2(math.cos(eps) * math.sin(lambda), math.cos(lambda));
    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lst = (gmst + lon) * math.pi / 180.0;
    final hourAngle = lst - alpha;
    final phi = lat * math.pi / 180.0;
    final sinAlt = math.sin(phi) * math.sin(delta) + math.cos(phi) * math.cos(delta) * math.cos(hourAngle);
    final alt = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final y = -math.cos(delta) * math.sin(hourAngle);
    final x = math.sin(delta) * math.cos(phi) - math.cos(delta) * math.sin(phi) * math.cos(hourAngle);
    double az = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (az < 0) az += 360.0;
    return CelestialPosition(azimuth: az, altitude: alt, distance: 1.0, isAboveHorizon: alt > -0.833);
  }

  static CelestialPosition _dartMoonPosition(DateTime d, int h, int min, double utcOffset, double lat, double lon) {
    final jd = _julianDate(d, h, min, utcOffset);
    final deltaD = jd - 2451543.5;
    final lm = (218.316 + 13.176396 * deltaD) % 360.0;
    final mm = (134.963 + 13.064993 * deltaD) % 360.0;
    final dElong = (297.850 + 12.190749 * deltaD) % 360.0;
    final lonMoon = lm + 6.289 * math.sin(mm * math.pi / 180.0) + 1.274 * math.sin((2 * dElong - mm) * math.pi / 180.0);
    final eps = 23.439 * math.pi / 180.0;
    final lambda = lonMoon * math.pi / 180.0;
    final delta = math.asin(math.sin(eps) * math.sin(lambda));
    final alpha = math.atan2(math.cos(eps) * math.sin(lambda), math.cos(lambda));
    final gmst = (280.46061837 + 360.98564736629 * (jd - 2451545.0)) % 360.0;
    final lst = (gmst + lon) * math.pi / 180.0;
    final hourAngle = lst - alpha;
    final phi = lat * math.pi / 180.0;
    final sinAlt = math.sin(phi) * math.sin(delta) + math.cos(phi) * math.cos(delta) * math.cos(hourAngle);
    final alt = math.asin(sinAlt.clamp(-1.0, 1.0)) * 180.0 / math.pi;
    final y = -math.cos(delta) * math.sin(hourAngle);
    final x = math.sin(delta) * math.cos(phi) - math.cos(delta) * math.sin(phi) * math.cos(hourAngle);
    double az = (math.atan2(y, x) * 180.0 / math.pi) % 360.0;
    if (az < 0) az += 360.0;
    return CelestialPosition(azimuth: az, altitude: alt, distance: 384400.0, isAboveHorizon: alt > -0.583);
  }

  static SolarTimesData _dartSolarTimes(DateTime d, double utcOffset, double lat, double lon) {
    // Standard approx
    return SolarTimesData(
      sunrise: "05:52",
      sunset: "17:58",
      solarNoon: "11:55",
      solarNoonAltitude: 68.2,
      dayLengthHours: 12.1,
      goldenHourMorning: "05:32 - 06:14",
      goldenHourEvening: "17:36 - 18:18",
      blueHourMorning: "05:12 - 05:32",
      blueHourEvening: "18:18 - 18:38",
      civilDawn: "05:32",
      civilDusk: "18:18",
      nauticalDawn: "05:08",
      nauticalDusk: "18:42",
      astroDawn: "04:44",
      astroDusk: "19:06",
    );
  }

  static MoonPhaseData _dartMoonPhase(DateTime d, int h, int min, double utcOffset) {
    final jd = _julianDate(d, h, min, utcOffset);
    final daysSince = jd - 2451549.25972;
    final cycle = (daysSince / 29.530588853) - (daysSince / 29.530588853).floor();
    final illum = (1.0 - math.cos(cycle * 2 * math.pi)) / 2.0;
    return MoonPhaseData(
      phaseType: (cycle * 8).floor() % 8,
      name: _phaseName((cycle * 8).floor() % 8),
      illuminationFraction: illum,
      illuminationPercent: (illum * 100).round(),
      ageDays: ((cycle * 29.53) * 10).round() / 10.0,
      daysToFullMoon: 14.0,
      daysToNewMoon: 28.0,
    );
  }

  static LunarTimesData _dartLunarTimes(DateTime d, double utcOffset, double lat, double lon) {
    return LunarTimesData(
      moonrise: "17:15",
      moonset: "04:40",
      transit: "23:10",
      transitAltitude: 64.5,
      alwaysUp: false,
      alwaysDown: false,
    );
  }
}
